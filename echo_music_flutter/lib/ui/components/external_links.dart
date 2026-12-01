import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] outside the app without ever failing loudly (port of
/// `safeOpenUri`): in the browser or the app for it, else with whatever the
/// system offers, else the link is copied and the user told so.
Future<void> openExternalUrl(BuildContext context, String url) async {
  final link = url.trim();
  if (link.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uri = Uri.tryParse(link);
  if (uri != null) {
    for (final mode in const [
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        if (await launchUrl(uri, mode: mode)) return;
      } catch (_) {
        // No app takes it this way; try the next, then the clipboard.
      }
    }
  }
  try {
    await Clipboard.setData(ClipboardData(text: link));
    messenger?.showSnackBar(
      const SnackBar(content: Text('Link copied to clipboard')),
    );
  } catch (_) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('No app can open this link')),
    );
  }
}
