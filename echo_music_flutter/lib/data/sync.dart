import 'package:flutter/foundation.dart';

import '../innertube/models/yt_item.dart';
import '../innertube/youtube.dart';
import '../playback/media_metadata.dart';
import 'database.dart';
import 'settings.dart';

/// Pulls the signed-in user's YouTube Music library into the local
/// database (port of the essential parts of `SyncUtils.kt`).
class SyncManager extends ChangeNotifier {
  SyncManager._();
  static final SyncManager instance = SyncManager._();

  bool syncing = false;
  String? status;
  DateTime? lastSync;

  Future<void> syncAll() async {
    if (syncing ||
        !Settings.instance.isLoggedIn ||
        !Settings.instance.ytmSync) {
      return;
    }
    syncing = true;
    notifyListeners();
    try {
      var likedSongsSynced = false;
      await _step('Syncing liked songs…', () async {
        likedSongsSynced = await syncLikedSongs();
      });
      await _step('Syncing albums…', syncLikedAlbums);
      await _step('Syncing artists…', syncArtists);
      await _step('Syncing playlists…', syncSavedPlaylists);
      // Advance the watermark only when every local like reached YouTube
      // Music; otherwise the next sync would unlike the ones that failed (#851).
      if (likedSongsSynced) Settings.instance.lastFullSync = DateTime.now();
      lastSync = DateTime.now();
      status = 'Library synced';
    } catch (e) {
      status = 'Sync failed: $e';
      debugPrint('sync failed: $e');
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _step(String label, Future<void> Function() fn) async {
    status = label;
    notifyListeners();
    try {
      await fn();
    } catch (e) {
      debugPrint('$label failed: $e');
    }
  }

  /// Returns whether every local like is on YouTube Music (port of
  /// `executeSyncLikedSongs`).
  Future<bool> syncLikedSongs() async {
    final page = await YouTube.instance.playlistCompleted('LM');
    return applyLikedSongs(
      page.songs,
      lastFullSync: Settings.instance.lastFullSync,
      likeRemote: (id) => YouTube.instance.likeVideo(id, true),
    );
  }

  /// Merges the remote "Liked music" list ([remote], newest first) into the
  /// database. Local likes missing remotely are uploaded through [likeRemote]
  /// when they are newer than [lastFullSync] (or there was no full sync yet),
  /// and unliked otherwise. Returns false if any upload failed.
  @visibleForTesting
  Future<bool> applyLikedSongs(
    List<SongItem> remote, {
    required DateTime? lastFullSync,
    required Future<void> Function(String id) likeRemote,
  }) async {
    final db = AppDatabase.instance;
    final remoteIds = remote.map((s) => s.id).toSet();
    final local = await db.likedSongs();
    var allLikesPushed = true;

    if (remote.isEmpty && local.isNotEmpty) {
      // An empty LM page next to local likes is far likelier a bad response
      // than an emptied library: keep the local likes (#851).
      debugPrint(
        'syncLikedSongs: remote LM is empty with ${local.length} local likes; '
        'keeping them',
      );
    } else {
      for (final s in local) {
        if (remoteIds.contains(s.id) || s.song.isLocal) continue;
        try {
          final likedDate = s.song.likedDate;
          if (lastFullSync == null ||
              likedDate == null ||
              likedDate.isAfter(lastFullSync)) {
            try {
              await likeRemote(s.id);
            } catch (e) {
              allLikesPushed = false;
              debugPrint('Failed to like song on YouTube: ${s.id}: $e');
            }
            if (likedDate == null) await db.setLiked(s.id, true);
          } else {
            await db.setLiked(s.id, false);
          }
        } catch (e) {
          allLikesPushed = false;
          debugPrint('Failed to update song ${s.id}: $e');
        }
      }
    }

    // LM lists the newest like first. Give each track a likedDate one second
    // older than the track above it, so "date liked" keeps that order (#849).
    final now = DateTime.now();
    for (var i = 0; i < remote.length; i++) {
      final s = remote[i];
      try {
        await db.insertSong(MediaMetadata.fromSongItem(s));
        await db.setLiked(
          s.id,
          true,
          likedDate: now.subtract(Duration(seconds: i)),
        );
      } catch (e) {
        debugPrint('Failed to process liked song ${s.id}: $e');
      }
    }
    return allLikesPushed;
  }

  Future<void> syncLikedAlbums() async {
    final db = AppDatabase.instance;
    final page = await YouTube.instance.libraryCompleted(
      'FEmusic_liked_albums',
    );
    final remote = page.items.whereType<AlbumItem>().toList();
    final remoteIds = remote.map((a) => a.browseId).toSet();
    for (final a in remote) {
      final existing = await db.album(a.browseId);
      if (existing?.bookmarkedAt != null) continue;
      try {
        final full = await YouTube.instance.album(a.browseId);
        await db.upsertAlbum(full.album, full.songs);
      } catch (_) {
        await db.upsertAlbum(a, const []);
      }
      await db.setAlbumBookmarked(a.browseId, true);
    }
    for (final a in await db.libraryAlbums()) {
      if (!remoteIds.contains(a.album.id)) {
        await db.setAlbumBookmarked(a.album.id, false);
      }
    }
  }

  Future<void> syncArtists() async {
    final db = AppDatabase.instance;
    final page = await YouTube.instance.libraryCompleted(
      'FEmusic_library_corpus_artists',
    );
    final remote = page.items.whereType<ArtistItem>().toList();
    final remoteIds = remote.map((a) => a.id).toSet();
    for (final a in remote) {
      await db.upsertArtist(a);
      await db.setArtistBookmarked(a.id, true);
    }
    for (final a in await db.libraryArtists(bookmarkedOnly: true)) {
      if (!remoteIds.contains(a.artist.id)) {
        await db.setArtistBookmarked(a.artist.id, false);
      }
    }
  }

  Future<void> syncSavedPlaylists() async {
    final page = await YouTube.instance.libraryCompleted(
      'FEmusic_liked_playlists',
    );
    await applySavedPlaylists(page.items.whereType<PlaylistItem>().toList());
  }

  /// Saves the remote library playlists locally and drops synced ones that
  /// are gone remotely, unless the remote list is empty (#788).
  @visibleForTesting
  Future<void> applySavedPlaylists(List<PlaylistItem> playlists) async {
    final db = AppDatabase.instance;
    final remote = playlists
        .where((p) => p.id != 'LM' && p.id != 'SE')
        .toList();
    final remoteIds = remote.map((p) => p.id).toSet();
    for (final p in remote) {
      final existing = await db.playlistByBrowseId(p.id);
      if (existing != null) continue;
      await db.createPlaylist(
        p.title,
        browseId: p.id,
        isEditable: p.isEditable,
        thumbnailUrl: p.thumbnail,
      );
    }
    // An empty response is likelier a failed parse than an emptied library.
    if (remote.isEmpty) return;
    for (final pl in await db.playlists()) {
      final b = pl.playlist.browseId;
      if (b != null && !remoteIds.contains(b)) {
        await db.deletePlaylist(pl.playlist.id);
      }
    }
  }
}
