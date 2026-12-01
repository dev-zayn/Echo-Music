import 'package:flutter/material.dart';

import '../../core/utils.dart';
import '../../data/download_manager.dart';
import '../../playback/media_metadata.dart';
import 'common.dart';
import 'menus.dart';

/// Download toggle for a playlist or album header (port of the header
/// download button in `LocalPlaylistScreen.kt` / `OnlinePlaylistScreen.kt`).
///
/// The icon follows [DownloadManager.computeDownloadState] over [songIds].
/// A tap queues the songs that are not downloaded yet; when nothing is
/// missing it removes the downloads (after a confirmation when they are all
/// complete and [confirmRemove] is set), which also cancels active ones.
class CollectionDownloadButton extends StatefulWidget {
  /// The songs whose state the icon shows (e.g. the loaded part of a
  /// paginated playlist).
  final List<String> songIds;

  /// The full collection, fetched on tap.
  final Future<List<MediaMetadata>> Function() songs;
  final bool confirmRemove;
  final double size;

  const CollectionDownloadButton({
    super.key,
    required this.songIds,
    required this.songs,
    this.confirmRemove = false,
    this.size = 40,
  });

  @override
  State<CollectionDownloadButton> createState() =>
      _CollectionDownloadButtonState();
}

class _CollectionDownloadButtonState extends State<CollectionDownloadButton> {
  bool _busy = false;

  Future<void> _onTap() async {
    final dm = DownloadManager.instance;
    setState(() => _busy = true);
    try {
      final all = (await widget.songs()).where((m) => !m.isLocal).toList();
      if (!mounted || all.isEmpty) return;
      final missing = dm.missing(all);
      if (missing.isNotEmpty) {
        await dm.downloadAll(missing);
        if (mounted) showSnack(context, 'Downloading ${missing.length} songs');
        return;
      }
      final ids = all.map((m) => m.id).toList();
      if (widget.confirmRemove &&
          dm.collectionState(ids) == CollectionDownloadState.completed) {
        final ok = await showConfirmDialog(
          context,
          'Remove ${ids.length} downloaded songs?',
          confirm: 'Remove',
        );
        if (!ok) return;
      }
      final downloads = dm.progress;
      for (final id in ids) {
        if (DownloadManager.hasDownload(id, downloads)) await dm.remove(id);
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Download failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DownloadManager.instance,
      builder: (context, _) {
        final state = DownloadManager.instance.collectionState(widget.songIds);
        return RoundIconButton(
          icon: switch (state) {
            CollectionDownloadState.completed => Icons.offline_pin_rounded,
            CollectionDownloadState.downloading => Icons.downloading_rounded,
            CollectionDownloadState.stopped => Icons.download_rounded,
          },
          size: widget.size,
          filled: state == CollectionDownloadState.completed,
          onPressed: widget.songIds.isEmpty || _busy ? null : _onTap,
        );
      },
    );
  }
}
