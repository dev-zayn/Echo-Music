// Offline tests for the library data / sync / download logic ported from
// upstream (playlist positions #861, liked-songs order and guards #849/#851,
// saved-playlist guard #788, download order #605, download state sync).
import 'package:echo_music/data/database.dart';
import 'package:echo_music/data/download_manager.dart';
import 'package:echo_music/data/sync.dart';
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/playback/media_metadata.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MediaMetadata meta(String id, {bool isLocal = false}) => MediaMetadata(
  id: id,
  title: 'Song $id',
  artists: const [Artist(name: 'Artist', id: 'UCartist')],
  isLocal: isLocal,
  localPath: isLocal ? '/music/$id.mp3' : null,
);

SongItem songItem(String id) => SongItem(
  id: id,
  title: 'Song $id',
  artists: const [Artist(name: 'Artist', id: 'UCartist')],
  thumbnail: '',
);

void main() {
  sqfliteFfiInit();
  final db = AppDatabase.instance;
  late Database raw;

  setUp(() async {
    raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.attachForTesting(raw);
  });

  tearDown(() => raw.close());

  Future<List<String>> ids(Future<List<Song>> songs) async =>
      (await songs).map((s) => s.id).toList();

  group('playlist positions', () {
    test('adding after a removal gap appends past the last position', () async {
      final pl = await db.createPlaylist('p');
      await db.addToPlaylist(pl.id, [
        for (final id in 'ABCDE'.split('')) meta(id),
      ]);
      // A non-compacting removal (the #861 trigger) leaves positions 0,2,3,4.
      await raw.delete(
        'playlist_song_map',
        where: 'playlistId = ? AND songId = ?',
        whereArgs: [pl.id, 'B'],
      );
      await db.addToPlaylist(pl.id, [meta('F')]);

      final positions = [
        for (final m in await db.playlistSongMaps(pl.id)) m['position'] as int,
      ];
      expect(positions, [0, 2, 3, 4, 5]);
      expect(await ids(db.playlistSongs(pl.id)), ['A', 'C', 'D', 'E', 'F']);
    });

    test(
      'removal shifts later songs up and returns the removed rows',
      () async {
        final pl = await db.createPlaylist('p');
        await db.addToPlaylist(pl.id, [meta('A'), meta('B'), meta('C')]);
        await db.addToPlaylist(pl.id, [
          meta('B'),
          meta('D'),
        ], allowDuplicates: true);
        await raw.update(
          'playlist_song_map',
          {'setVideoId': 'set-B'},
          where: 'songId = ?',
          whereArgs: ['B'],
        );

        final removed = await db.removeSongsFromPlaylist(pl.id, {'B'});
        expect(removed.map((m) => m['songId']), ['B', 'B']);
        expect(removed.map((m) => m['setVideoId']), ['set-B', 'set-B']);
        expect(
          [for (final m in await db.playlistSongMaps(pl.id)) m['position']],
          [0, 1, 2],
        );

        await db.addToPlaylist(pl.id, [meta('E')]);
        expect(await ids(db.playlistSongs(pl.id)), ['A', 'C', 'D', 'E']);
      },
    );

    test('removeFromPlaylist removes one song', () async {
      final pl = await db.createPlaylist('p');
      await db.addToPlaylist(pl.id, [meta('A'), meta('B'), meta('C')]);
      await db.removeFromPlaylist(pl.id, 'A');
      expect(
        [for (final m in await db.playlistSongMaps(pl.id)) m['position']],
        [0, 1],
      );
      expect(await ids(db.playlistSongs(pl.id)), ['B', 'C']);
    });

    test('playlistDuplicates lists the songs already present', () async {
      final pl = await db.createPlaylist('p');
      await db.addToPlaylist(pl.id, [meta('A'), meta('B')]);
      expect(await db.playlistDuplicates(pl.id, ['B', 'C', 'A']), {'A', 'B'});
      expect(await db.playlistDuplicates(pl.id, ['C']), isEmpty);
      expect(await db.playlistDuplicates(pl.id, []), isEmpty);
    });

    test('equal positions keep insertion order', () async {
      final pl = await db.createPlaylist('p');
      await db.addToPlaylist(pl.id, [meta('A'), meta('B'), meta('C')]);
      await raw.update('playlist_song_map', {'position': 0});
      expect(await ids(db.playlistSongs(pl.id)), ['A', 'B', 'C']);
    });
  });

  group('liked songs sync', () {
    final sync = SyncManager.instance;
    Future<void> noPush(String id) async {}

    test('keeps the remote order, newest first (#849)', () async {
      final ok = await sync.applyLikedSongs(
        [songItem('A'), songItem('B'), songItem('C')],
        lastFullSync: null,
        likeRemote: noPush,
      );
      expect(ok, isTrue);
      expect(await ids(db.likedSongs()), ['A', 'B', 'C']);
      expect(await ids(db.likedSongs(desc: false)), ['C', 'B', 'A']);
    });

    test('re-dates songs that were already liked (#849)', () async {
      await db.insertSong(meta('C'));
      await db.setLiked(
        'C',
        true,
        likedDate: DateTime.now().add(const Duration(hours: 1)),
      );
      await sync.applyLikedSongs(
        [songItem('A'), songItem('B'), songItem('C')],
        lastFullSync: DateTime.now().subtract(const Duration(days: 1)),
        likeRemote: noPush,
      );
      expect(await ids(db.likedSongs()), ['A', 'B', 'C']);
    });

    test('likedDate ties fall back to row order', () async {
      final at = DateTime(2026, 1, 1);
      for (final id in ['X', 'Y', 'Z']) {
        await db.insertSong(meta(id));
        await db.setLiked(id, true, likedDate: at);
      }
      expect(await ids(db.likedSongs()), ['Z', 'Y', 'X']);
      expect(await ids(db.likedSongs(desc: false)), ['X', 'Y', 'Z']);
    });

    test('an empty remote list keeps local likes (#851)', () async {
      await db.insertSong(meta('L'));
      await db.setLiked('L', true, likedDate: DateTime(2026, 1, 1));
      final pushed = <String>[];
      final ok = await sync.applyLikedSongs(
        const [],
        lastFullSync: DateTime(2026, 6, 1),
        likeRemote: (id) async => pushed.add(id),
      );
      expect(ok, isTrue);
      expect(pushed, isEmpty);
      expect(await db.isLiked('L'), isTrue);
    });

    test('without a full sync, local likes are uploaded (#851)', () async {
      await db.insertSong(meta('L'));
      await db.setLiked('L', true, likedDate: DateTime(2026, 1, 1));
      final pushed = <String>[];
      final ok = await sync.applyLikedSongs(
        [songItem('A')],
        lastFullSync: null,
        likeRemote: (id) async => pushed.add(id),
      );
      expect(ok, isTrue);
      expect(pushed, ['L']);
      expect(await db.isLiked('L'), isTrue);
    });

    test('likes older than the last full sync are dropped, newer ones '
        'uploaded', () async {
      final lastFullSync = DateTime(2026, 6, 1);
      await db.insertSong(meta('Old'));
      await db.setLiked('Old', true, likedDate: DateTime(2026, 5, 1));
      await db.insertSong(meta('New'));
      await db.setLiked('New', true, likedDate: DateTime(2026, 7, 1));
      final pushed = <String>[];
      final ok = await sync.applyLikedSongs(
        [songItem('A')],
        lastFullSync: lastFullSync,
        likeRemote: (id) async => pushed.add(id),
      );
      expect(ok, isTrue);
      expect(pushed, ['New']);
      expect(await db.isLiked('Old'), isFalse);
      expect(await db.isLiked('New'), isTrue);
    });

    test('a failed upload keeps the like and reports false', () async {
      await db.insertSong(meta('L'));
      await db.setLiked('L', true, likedDate: DateTime(2026, 7, 1));
      final ok = await sync.applyLikedSongs(
        [songItem('A')],
        lastFullSync: DateTime(2026, 6, 1),
        likeRemote: (id) async => throw Exception('offline'),
      );
      expect(ok, isFalse);
      expect(await db.isLiked('L'), isTrue);
    });

    test('local files are neither uploaded nor unliked', () async {
      await db.insertSong(meta('F', isLocal: true));
      await db.setLiked('F', true, likedDate: DateTime(2026, 1, 1));
      final pushed = <String>[];
      await sync.applyLikedSongs(
        [songItem('A')],
        lastFullSync: DateTime(2026, 6, 1),
        likeRemote: (id) async => pushed.add(id),
      );
      expect(pushed, isEmpty);
      expect(await db.isLiked('F'), isTrue);
    });
  });

  group('saved playlists sync (#788)', () {
    final sync = SyncManager.instance;

    test('an empty remote list keeps synced playlists', () async {
      await db.createPlaylist('X', browseId: 'PLx');
      await sync.applySavedPlaylists(const [
        PlaylistItem(id: 'LM', title: 'Liked music'),
      ]);
      expect(await db.playlistByBrowseId('PLx'), isNotNull);
    });

    test('playlists gone remotely are dropped, new ones added', () async {
      await db.createPlaylist('X', browseId: 'PLx');
      final local = await db.createPlaylist('Mine');
      await sync.applySavedPlaylists(const [
        PlaylistItem(id: 'PLy', title: 'Y'),
      ]);
      expect(await db.playlistByBrowseId('PLx'), isNull);
      expect(await db.playlistByBrowseId('PLy'), isNotNull);
      expect(await db.playlist(local.id), isNotNull);
    });
  });

  group('downloads', () {
    test(
      'newest download first, ties broken by download order (#605)',
      () async {
        for (final id in ['a', 'b', 'c']) {
          await db.insertSong(meta(id));
          await db.putDownload(id, '$id.m4a', 'audio/mp4', 1);
        }
        await raw.update('download', {'dateDownload': 1000});
        expect(await ids(db.downloadedSongs()), ['c', 'b', 'a']);

        await raw.update(
          'download',
          {'dateDownload': 2000},
          where: 'songId = ?',
          whereArgs: ['a'],
        );
        expect(await ids(db.downloadedSongs()), ['a', 'c', 'b']);
      },
    );

    test('putDownload creates a missing song row', () async {
      await db.putDownload('zz', 'zz.m4a', 'audio/mp4', 10, title: 'Lost');
      final s = await db.song('zz');
      expect(s?.title, 'Lost');
      expect(s?.song.dateDownload, isNotNull);
      expect(await ids(db.downloadedSongs()), ['zz']);
    });

    test('putDownload keeps an existing song row', () async {
      await db.insertSong(meta('a'));
      await db.putDownload('a', 'a.m4a', 'audio/mp4', 10, title: 'Other');
      final s = await db.song('a');
      expect(s?.title, 'Song a');
      expect(s?.artists.map((a) => a.name), ['Artist']);
      expect(s?.song.dateDownload, isNotNull);
    });

    test('removeDownload clears the download and the song date', () async {
      await db.insertSong(meta('a'));
      await db.putDownload('a', 'a.m4a', 'audio/mp4', 10);
      await db.removeDownload('a');
      expect(await ids(db.downloadedSongs()), isEmpty);
      expect((await db.song('a'))?.song.dateDownload, isNull);
    });

    test(
      'reconcileDownloads syncs song dates with the download table',
      () async {
        await db.insertSong(meta('a'));
        await db.insertSong(meta('b'));
        await db.putDownload('a', 'a.m4a', 'audio/mp4', 10);
        await raw.update('download', {'dateDownload': 4242});
        await raw.update(
          'song',
          {'dateDownload': 99},
          where: 'id = ?',
          whereArgs: ['b'],
        );

        await db.reconcileDownloads();
        expect(
          (await db.song('a'))?.song.dateDownload?.millisecondsSinceEpoch,
          4242,
        );
        expect((await db.song('b'))?.song.dateDownload, isNull);
      },
    );
  });

  group('collection download state', () {
    const completed = DownloadProgress(DownloadState.completed, 1);
    const downloading = DownloadProgress(DownloadState.downloading, 0.5);
    const queued = DownloadProgress(DownloadState.queued, 0);
    const failed = DownloadProgress(DownloadState.failed, 0);
    final state = DownloadManager.computeDownloadState;

    test('all completed is completed', () {
      expect(
        state(['s1', 's2'], {'s1': completed, 's2': completed}),
        CollectionDownloadState.completed,
      );
    });

    test('partly completed with an active download is downloading', () {
      // The old `all { queued || downloading || completed }` check fell back
      // to stopped here and re-queued the playlist in a loop.
      expect(
        state(['s1', 's2', 's3'], {'s1': completed, 's2': downloading}),
        CollectionDownloadState.downloading,
      );
      expect(
        state(['s1', 's2'], {'s1': queued}),
        CollectionDownloadState.downloading,
      );
    });

    test('idle, failed, empty or missing collections are stopped', () {
      expect(
        state(['s1', 's2'], {'s1': failed}),
        CollectionDownloadState.stopped,
      );
      expect(state(['s1'], const {}), CollectionDownloadState.stopped);
      expect(
        state(const [], {'s1': completed}),
        CollectionDownloadState.stopped,
      );
      expect(state(null, {'s1': completed}), CollectionDownloadState.stopped);
    });

    test('lifecycle transitions', () {
      final songs = ['s1', 's2'];
      expect(state(songs, const {}), CollectionDownloadState.stopped);
      expect(state(songs, {'s1': queued}), CollectionDownloadState.downloading);
      expect(
        state(songs, {'s1': downloading, 's2': queued}),
        CollectionDownloadState.downloading,
      );
      expect(
        state(songs, {'s1': completed, 's2': downloading}),
        CollectionDownloadState.downloading,
      );
      expect(
        state(songs, {'s1': completed, 's2': completed}),
        CollectionDownloadState.completed,
      );
    });

    test('hasDownload covers completed, queued and downloading only', () {
      final downloads = {
        'completed': completed,
        'queued': queued,
        'downloading': downloading,
        'failed': failed,
      };
      expect(DownloadManager.hasDownload('completed', downloads), isTrue);
      expect(DownloadManager.hasDownload('queued', downloads), isTrue);
      expect(DownloadManager.hasDownload('downloading', downloads), isTrue);
      expect(DownloadManager.hasDownload('failed', downloads), isFalse);
      expect(DownloadManager.hasDownload('missing', downloads), isFalse);
    });
  });
}
