import 'package:flutter/material.dart';

import '../../data/settings.dart';
import '../../lyrics/lyrics_provider_registry.dart';

/// "Lyrics provider priority": drag the enabled providers into the order
/// they are tried in (port of the provider-priority dialog in
/// `ContentSettings.kt`). Disabled providers keep their place after them.
Future<void> showLyricsProviderOrderSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => const _ProviderOrderSheet(),
  );
}

class _ProviderOrderSheet extends StatefulWidget {
  const _ProviderOrderSheet();

  @override
  State<_ProviderOrderSheet> createState() => _ProviderOrderSheetState();
}

class _ProviderOrderSheetState extends State<_ProviderOrderSheet> {
  late final List<String> _normalized;
  late final List<String> _enabled;

  @override
  void initState() {
    super.initState();
    final s = Settings.instance;
    final enabled = {
      if (s.enableBetterLyrics) LyricsProviderRegistry.betterLyrics,
      if (s.enableLrcLib) LyricsProviderRegistry.lrcLib,
      if (s.enableKugou) LyricsProviderRegistry.kugou,
      if (s.enableYouTubeLyrics) LyricsProviderRegistry.youTubeMusic,
    };
    _normalized = LyricsProviderRegistry.orderedProviderNames(
      s.lyricsProviderOrder,
    );
    _enabled = _normalized.where(enabled.contains).toList();
  }

  void _reorder(int from, int to) {
    setState(() => _enabled.insert(to, _enabled.removeAt(from)));
    final rest = _normalized.where((n) => !_enabled.contains(n));
    Settings.instance.lyricsProviderOrder =
        LyricsProviderRegistry.serializeProviderOrder([..._enabled, ...rest]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Lyrics provider priority',
              style: theme.textTheme.titleLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Drag to reorder which provider is tried first',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (_enabled.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No lyrics provider is enabled'),
            )
          else
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: _enabled.length,
                onReorderItem: _reorder,
                itemBuilder: (context, i) {
                  final name = _enabled[i];
                  return ListTile(
                    key: ValueKey(name),
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text(
                        '${i + 1}',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    title: Text(LyricsProviderRegistry.displayName(name)),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(Icons.drag_handle_rounded),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
