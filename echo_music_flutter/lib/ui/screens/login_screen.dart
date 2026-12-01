import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/settings.dart';
import '../../data/sync.dart';
import '../../innertube/models/yt_item.dart';
import '../../innertube/youtube.dart';
import '../../stream/stream_resolver.dart';
import 'login_rules.dart';

/// Google sign-in inside a WebView; captures the music.youtube.com cookies,
/// visitorData and dataSyncId (port of `LoginScreen.kt`).
///
/// Google's 2-step verification must be able to run to the end: pop-ups
/// load in the page, app links and outside pages go to the system instead of
/// an error page, and sign-in also completes on a YouTube page other than
/// music.youtube.com (or a Google page on its way back) once the session
/// cookie is there. An account whose details cannot be read is still saved.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _completing = false;
  String? _status;

  /// Read from every YouTube page that loads: the last page may not have
  /// them.
  String? _visitorData;
  String? _dataSyncId;

  static const _loginUrl =
      'https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com';
  // A browser's user agent, not the WebView's: Google turns embedded
  // WebViews away during 2-step verification.
  static const _userAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

  Future<String?> _readYtConfig(
    InAppWebViewController controller,
    String key,
  ) async {
    try {
      final v = await controller.evaluateJavascript(
        source:
            '(function() { return (window.yt && window.yt.config_) ? window.yt.config_.$key : null; })();',
      );
      final s = v?.toString();
      if (s == null || s.isEmpty || s == 'null') return null;
      return s;
    } catch (_) {
      return null;
    }
  }

  static String _cookieHeader(List<Cookie> cookies) =>
      cookies.map((c) => '${c.name}=${c.value}').join('; ');

  Future<String> _cookieFor(String pageUrl) async {
    final manager = CookieManager.instance();
    final music = _cookieHeader(
      await manager.getCookies(url: WebUri('https://music.youtube.com')),
    );
    var page = '';
    if (music.isEmpty && pageUrl.startsWith('http')) {
      page = _cookieHeader(await manager.getCookies(url: WebUri(pageUrl)));
    }
    return effectiveLoginCookie(
      musicCookie: music,
      pageCookie: page,
      pageUrl: pageUrl,
    );
  }

  Future<void> _onLoadStop(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    final u = url?.toString() ?? '';
    if (u.contains('youtube.com')) {
      final visitor = await _readYtConfig(controller, 'VISITOR_DATA');
      if (visitor != null) _visitorData = visitor;
      final dataSync = await _readYtConfig(controller, 'DATASYNC_ID');
      if (dataSync != null) _dataSyncId = dataSync.split('||').first;
    }
    if (_completing || !mounted) return;
    final String cookie;
    try {
      cookie = await _cookieFor(u);
    } catch (_) {
      return;
    }
    if (!isLoginComplete(url: u, cookie: cookie) || _completing) return;
    await _completeLogin(controller, cookie);
  }

  Future<void> _completeLogin(
    InAppWebViewController controller,
    String cookie,
  ) async {
    _completing = true;
    setState(() => _status = 'Finishing sign in…');
    try {
      final yt = YouTube.instance;
      final visitorData = _visitorData ?? yt.visitorData ?? '';
      final dataSyncId = _dataSyncId ?? '';
      yt.cookie = cookie;
      yt.dataSyncId = dataSyncId.isEmpty ? null : dataSyncId;
      if (visitorData.isNotEmpty) yt.visitorData = visitorData;
      AccountInfo? info;
      try {
        info = await yt.accountInfo();
      } catch (_) {
        // Signed in all the same: keep the account under a placeholder name
        // rather than leave the page stuck.
      }
      await Settings.instance.saveAccount(
        cookie: cookie,
        visitorData: visitorData,
        dataSyncId: dataSyncId,
        name: info?.name ?? 'YouTube Music',
        email: info?.email,
        channelHandle: info?.channelHandle,
        avatarUrl: info?.thumbnailUrl,
      );
      StreamResolver.instance.clearCache();
      SyncManager.instance.syncAll();
      try {
        await controller.stopLoading();
      } catch (_) {}
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop(true);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            info != null ? 'Logged in as ${info.name}' : 'Logged in',
          ),
        ),
      );
    } catch (e) {
      _completing = false;
      if (mounted) setState(() => _status = 'Sign-in failed: $e');
    }
  }

  Future<NavigationActionPolicy> _onNavigation(
    InAppWebViewController controller,
    NavigationAction action,
  ) async {
    final uri = action.request.url;
    switch (loginNavigationFor(uri, isMainFrame: action.isForMainFrame)) {
      case LoginNavigation.allow:
        return NavigationActionPolicy.ALLOW;
      case LoginNavigation.cancel:
        return NavigationActionPolicy.CANCEL;
      case LoginNavigation.openExternally:
        try {
          await launchUrl(uri!, mode: LaunchMode.externalApplication);
        } catch (_) {
          // No app for it: the sign-in page stays as it was.
        }
        return NavigationActionPolicy.CANCEL;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      // flutter_inappwebview has no Linux implementation.
      body: Platform.isLinux
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Signing in isn\'t available on Linux yet. '
                  'Everything else works without an account.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Column(
              children: [
                if (_status != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        if (_completing)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(_status!)),
                      ],
                    ),
                  ),
                Expanded(
                  child: InAppWebView(
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      databaseEnabled: true,
                      // Pop-ups of the 2-step verification open in this
                      // WebView instead of being blocked.
                      javaScriptCanOpenWindowsAutomatically: true,
                      useShouldOverrideUrlLoading: true,
                      mixedContentMode:
                          MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
                      supportZoom: true,
                      builtInZoomControls: true,
                      displayZoomControls: false,
                      userAgent: _userAgent,
                      sharedCookiesEnabled: true,
                      thirdPartyCookiesEnabled: true,
                    ),
                    onWebViewCreated: (c) async {
                      // Start from no session, before the first page loads,
                      // so an old session can't finish the sign-in by itself.
                      try {
                        await CookieManager.instance().deleteAllCookies();
                      } catch (_) {}
                      await c.loadUrl(
                        urlRequest: URLRequest(url: WebUri(_loginUrl)),
                      );
                    },
                    shouldOverrideUrlLoading: _onNavigation,
                    onLoadStop: _onLoadStop,
                  ),
                ),
              ],
            ),
    );
  }
}
