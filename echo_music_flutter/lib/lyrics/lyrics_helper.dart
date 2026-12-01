import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database.dart';
import '../data/settings.dart';
import '../innertube/models/yt_item.dart';
import '../innertube/youtube.dart';
import '../playback/media_metadata.dart';
import 'lyrics_provider_registry.dart';
import 'lyrics_utils.dart';
import 'providers/better_lyrics.dart';
import 'providers/kugou.dart';
import 'providers/lrclib.dart';

const lyricsNotFound = 'LYRICS_NOT_FOUND';

class LyricsWithProvider {
  final String lyrics;
  final String provider;
  const LyricsWithProvider(this.lyrics, this.provider);
  bool get isNotFound => lyrics == lyricsNotFound;
  bool get isSynced => !isNotFound && LyricsUtils.isSynced(lyrics);
}

typedef _ProviderFn = Future<String?> Function(MediaMetadata m);

/// Port of `LyricsHelper.kt`: queries the enabled providers in parallel, in
/// the user's provider order, and keeps the earliest provider that returned
/// lyrics (synced or not) once every provider before it has failed. Results
/// are cached in the `lyrics` table.
class LyricsHelper {
  LyricsHelper._();
  static final instance = LyricsHelper._();

  /// Per-provider bound, as upstream's `PROVIDER_TIMEOUT_MS`.
  static const _providerTimeout = Duration(seconds: 5);

  final _memory = <String, LyricsWithProvider>{};

  /// One shared fetch per song: callers asking while it runs await the same
  /// future, and the entry is dropped when it completes.
  final _inFlight = <String, Future<LyricsWithProvider>>{};

  /// Enabled providers in the saved order (missing ones appended).
  List<(String, _ProviderFn)> _providers() {
    final s = Settings.instance;
    final fns = <String, _ProviderFn>{
      if (s.enableBetterLyrics)
        LyricsProviderRegistry.betterLyrics: (m) =>
            BetterLyricsProvider.instance.getLyrics(
              m.title,
              m.artistsText,
              m.duration,
              album: m.album?.name,
            ),
      if (s.enableLrcLib)
        LyricsProviderRegistry.lrcLib: (m) => LrcLibProvider.instance.getLyrics(
          m.title,
          m.artistsText,
          m.duration,
          album: m.album?.name,
        ),
      if (s.enableKugou)
        LyricsProviderRegistry.kugou: (m) => KuGouProvider.instance.getLyrics(
          m.title,
          m.artistsText,
          m.duration,
          album: m.album?.name,
        ),
      if (s.enableYouTubeLyrics)
        LyricsProviderRegistry.youTubeMusic: _youtubeLyrics,
    };
    return [
      for (final name in LyricsProviderRegistry.orderedProviderNames(
        s.lyricsProviderOrder,
      ))
        if (fns[name] case final fn?) (name, fn),
    ];
  }

  Future<String?> _youtubeLyrics(MediaMetadata m) async {
    if (m.isLocal) return null;
    final next = await YouTube.instance.next(WatchEndpoint(videoId: m.id));
    final ep = next.lyricsEndpoint;
    if (ep == null) return null;
    return YouTube.instance.lyrics(ep);
  }

  Future<LyricsWithProvider> getLyrics(
    MediaMetadata m, {
    bool refresh = false,
  }) async {
    if (!refresh) {
      final cached = _memory[m.id];
      if (cached != null) return cached;
      final db = await AppDatabase.instance.getLyrics(m.id);
      if (db != null && db.lyrics != lyricsNotFound) {
        final r = LyricsWithProvider(db.lyrics, db.provider);
        _memory[m.id] = r;
        return r;
      }
    }
    final existing = _inFlight[m.id];
    if (existing != null) return existing;
    final shared = _fetchAndStore(m);
    _inFlight[m.id] = shared;
    try {
      return await shared;
    } finally {
      if (identical(_inFlight[m.id], shared)) _inFlight.remove(m.id);
    }
  }

  Future<LyricsWithProvider> _fetchAndStore(MediaMetadata m) async {
    final out = await _fetchFirstChoice(m);
    _memory[m.id] = out;
    if (!out.isNotFound) {
      try {
        await AppDatabase.instance.putLyrics(m.id, out.lyrics, out.provider);
      } catch (e) {
        debugPrint('lyrics store failed: $e');
      }
    }
    return out;
  }

  /// Returns as soon as the provider order decides: no waiting for later
  /// providers once an earlier one has answered.
  Future<LyricsWithProvider> _fetchFirstChoice(MediaMetadata m) {
    final providers = _providers();
    if (providers.isEmpty) {
      return Future.value(const LyricsWithProvider(lyricsNotFound, 'Unknown'));
    }
    final order = [for (final p in providers) p.$1];
    final outcomes = <String, ProviderOutcome>{};
    final lyricsByProvider = <String, String>{};
    final done = Completer<LyricsWithProvider>();
    for (final (name, fn) in providers) {
      unawaited(
        _fetchFromProvider(fn, m).then((lyrics) {
          if (done.isCompleted) return;
          final usable =
              (lyrics == null ||
                  lyrics.trim().isEmpty ||
                  lyrics == lyricsNotFound)
              ? null
              : lyrics;
          if (usable == null) {
            outcomes[name] = ProviderOutcome.failed;
          } else {
            lyricsByProvider[name] = usable;
            outcomes[name] = LyricsUtils.isSynced(usable)
                ? ProviderOutcome.synced
                : ProviderOutcome.unsynced;
          }
          switch (LyricsProviderRegistry.chooseProvider(order, outcomes)) {
            case ProviderSelected(:final name):
              done.complete(
                LyricsWithProvider(
                  lyricsByProvider[name]!,
                  LyricsProviderRegistry.displayName(name),
                ),
              );
            case ProviderNone():
              done.complete(
                const LyricsWithProvider(lyricsNotFound, 'Unknown'),
              );
            case ProviderPending():
              break;
          }
        }),
      );
    }
    return done.future;
  }

  Future<String?> _fetchFromProvider(_ProviderFn fn, MediaMetadata m) async {
    try {
      return await fn(m).timeout(_providerTimeout);
    } catch (_) {
      return null;
    }
  }

  /// Fetch results from every provider (for the "choose lyrics" sheet).
  Future<List<LyricsWithProvider>> getAllLyrics(MediaMetadata m) async {
    final providers = _providers();
    final results = await Future.wait(
      providers.map((p) async {
        try {
          final r = await p.$2(m).timeout(const Duration(seconds: 20));
          if (r == null || r.trim().isEmpty) return null;
          return LyricsWithProvider(
            r,
            LyricsProviderRegistry.displayName(p.$1),
          );
        } catch (_) {
          return null;
        }
      }),
    );
    return results.whereType<LyricsWithProvider>().toList();
  }

  Future<void> setLyrics(String id, LyricsWithProvider l) async {
    _memory[id] = l;
    await AppDatabase.instance.putLyrics(id, l.lyrics, l.provider);
  }

  void invalidate(String id) => _memory.remove(id);
}
