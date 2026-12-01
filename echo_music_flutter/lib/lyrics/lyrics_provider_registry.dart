/// Port of `LyricsProviderRegistry.kt`, limited to the providers this port
/// has. Names match the Android registry keys, so a saved order reads the
/// same on both apps.
class LyricsProviderRegistry {
  LyricsProviderRegistry._();

  static const betterLyrics = 'BetterLyrics';
  static const lrcLib = 'LrcLib';
  static const kugou = 'Kugou';
  static const youTubeMusic = 'YouTubeMusic';

  /// The Android default order, restricted to the providers ported here.
  static const List<String> defaultOrder = [
    betterLyrics,
    lrcLib,
    kugou,
    youTubeMusic,
  ];

  static List<String> get providerNames => defaultOrder;

  /// The saved order, with unknown names dropped and any provider missing
  /// from it appended in default order.
  static List<String> orderedProviderNames(String orderString) {
    if (orderString.trim().isEmpty) return List.of(defaultOrder);
    final saved = <String>[];
    for (final raw in orderString.split(',')) {
      final name = raw.trim();
      if (providerNames.contains(name) && !saved.contains(name)) {
        saved.add(name);
      }
    }
    return [...saved, ...defaultOrder.where((n) => !saved.contains(n))];
  }

  static String serializeProviderOrder(List<String> providers) =>
      providers.where(providerNames.contains).join(',');

  /// Picks the earliest provider in [order] that returned lyrics (synced or
  /// not), waiting while an earlier provider has not answered yet.
  static ProviderChoice chooseProvider(
    List<String> order,
    Map<String, ProviderOutcome> outcomes,
  ) {
    for (final name in order) {
      switch (outcomes[name]) {
        case null:
          return const ProviderPending();
        case ProviderOutcome.failed:
          continue;
        case ProviderOutcome.synced:
        case ProviderOutcome.unsynced:
          return ProviderSelected(name);
      }
    }
    return const ProviderNone();
  }

  static String displayName(String name) => switch (name) {
    betterLyrics => 'Better Lyrics',
    lrcLib => 'LrcLib',
    kugou => 'KuGou',
    youTubeMusic => 'YouTube Music',
    _ => name,
  };
}

enum ProviderOutcome { synced, unsynced, failed }

sealed class ProviderChoice {
  const ProviderChoice();
}

class ProviderPending extends ProviderChoice {
  const ProviderPending();
  @override
  bool operator ==(Object other) => other is ProviderPending;
  @override
  int get hashCode => 0;
}

class ProviderSelected extends ProviderChoice {
  final String name;
  const ProviderSelected(this.name);
  @override
  bool operator ==(Object other) =>
      other is ProviderSelected && other.name == name;
  @override
  int get hashCode => name.hashCode;
  @override
  String toString() => 'ProviderSelected($name)';
}

class ProviderNone extends ProviderChoice {
  const ProviderNone();
  @override
  bool operator ==(Object other) => other is ProviderNone;
  @override
  int get hashCode => 1;
}
