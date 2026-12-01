import 'package:echo_music/lyrics/lyrics_provider_registry.dart';
import 'package:echo_music/ui/player/lyrics_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirrors upstream `LyricsProviderOrderTest.kt`.
void main() {
  test('blank order uses the default order', () {
    expect(LyricsProviderRegistry.orderedProviderNames(''), [
      LyricsProviderRegistry.betterLyrics,
      LyricsProviderRegistry.lrcLib,
      LyricsProviderRegistry.kugou,
      LyricsProviderRegistry.youTubeMusic,
    ]);
  });

  test('partial order keeps saved names then appends missing ones', () {
    expect(LyricsProviderRegistry.orderedProviderNames('Kugou,LrcLib'), [
      LyricsProviderRegistry.kugou,
      LyricsProviderRegistry.lrcLib,
      LyricsProviderRegistry.betterLyrics,
      LyricsProviderRegistry.youTubeMusic,
    ]);
  });

  test('unknown and duplicate names are dropped', () {
    expect(
      LyricsProviderRegistry.orderedProviderNames(
        'YouLyPlus, LrcLib ,LrcLib,Paxsenix',
      ),
      [
        LyricsProviderRegistry.lrcLib,
        LyricsProviderRegistry.betterLyrics,
        LyricsProviderRegistry.kugou,
        LyricsProviderRegistry.youTubeMusic,
      ],
    );
    expect(
      LyricsProviderRegistry.serializeProviderOrder([
        'Kugou',
        'Nope',
        'LrcLib',
      ]),
      'Kugou,LrcLib',
    );
  });

  test('waits while an earlier provider has no outcome', () {
    expect(
      LyricsProviderRegistry.chooseProvider(
        ['Kugou', 'LrcLib'],
        {'LrcLib': ProviderOutcome.synced},
      ),
      const ProviderPending(),
    );
  });

  test('prefers an earlier unsynced result over a later synced one', () {
    expect(
      LyricsProviderRegistry.chooseProvider(
        ['Kugou', 'LrcLib'],
        {'Kugou': ProviderOutcome.unsynced, 'LrcLib': ProviderOutcome.synced},
      ),
      const ProviderSelected('Kugou'),
    );
  });

  test('selects the next provider only after earlier failures', () {
    expect(
      LyricsProviderRegistry.chooseProvider(
        ['Kugou', 'LrcLib'],
        {'Kugou': ProviderOutcome.failed, 'LrcLib': ProviderOutcome.synced},
      ),
      const ProviderSelected('LrcLib'),
    );
  });

  test('returns none when every provider failed', () {
    expect(
      LyricsProviderRegistry.chooseProvider(
        ['Kugou', 'LrcLib'],
        {'Kugou': ProviderOutcome.failed, 'LrcLib': ProviderOutcome.failed},
      ),
      const ProviderNone(),
    );
  });

  test('standard blur keeps the active line and neighbours sharp', () {
    expect(
      [for (var i = 0; i < 8; i++) lyricsLineBlurRadius(i, 2)],
      [0, 0, 0, 0, 0, 2, 4, 6],
    );
  });
}
