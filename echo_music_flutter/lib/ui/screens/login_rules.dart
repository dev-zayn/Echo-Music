/// Rules of the Google sign-in WebView (port of the checks in
/// `LoginScreen.kt`), kept apart from the WebView so they can be tested.
library;

/// Google, YouTube and their static, API and content domains (`.com` or a
/// country domain such as `.de`, `.co.in` or `.com.br`), plus g.co: the
/// sign-in, including 2-step verification, loads inside the WebView only from
/// these. Upstream's `\.[a-z.]+$` also matched hosts like
/// `google.com.evil.example`; the suffix here is limited to real country
/// domains.
final RegExp _allowedLoginHosts = RegExp(
  r'(^|\.)(google|youtube|gstatic|googleusercontent|googleapis|googlevideo)\.(com|[a-z]{2}|co\.[a-z]{2}|com\.[a-z]{2})$|^g\.co$',
  caseSensitive: false,
);

bool isAllowedLoginHost(String host) =>
    host.isNotEmpty && _allowedLoginHosts.hasMatch(host);

/// What the sign-in WebView does with a navigation.
enum LoginNavigation {
  /// Load it in the WebView.
  allow,

  /// Drop it.
  cancel,

  /// Drop it and hand the link to the system (browser or app).
  openExternally,
}

/// Schemes the WebView handles itself inside a page.
const _inPageSchemes = {'', 'about', 'data', 'blob', 'javascript'};

LoginNavigation loginNavigationFor(Uri? uri, {required bool isMainFrame}) {
  if (uri == null) return LoginNavigation.allow;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    // Frames inside the sign-in page (captcha, cookie checks) stay.
    if (!isMainFrame || isAllowedLoginHost(uri.host.toLowerCase())) {
      return LoginNavigation.allow;
    }
    return LoginNavigation.openExternally;
  }
  if (_inPageSchemes.contains(scheme)) return LoginNavigation.allow;
  // An app link (intent:, market:, …): the WebView would show an error page
  // and the sign-in would stall on it.
  return isMainFrame ? LoginNavigation.openExternally : LoginNavigation.cancel;
}

bool _isYouTubeHost(String host) =>
    host == 'youtube.com' || host.endsWith('.youtube.com');

/// The cookie to sign in with: music.youtube.com's, or else that of the
/// YouTube page that is open.
String effectiveLoginCookie({
  required String musicCookie,
  required String pageCookie,
  required String pageUrl,
}) {
  if (musicCookie.isNotEmpty) return musicCookie;
  final host = Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '';
  return _isYouTubeHost(host) ? pageCookie : '';
}

/// Whether the sign-in has finished when [url] has loaded: a YouTube page
/// (or a Google page on its way back to one, such as an interstitial after
/// 2-step verification) once YouTube's session cookie is set. SAPISID is
/// required: authorized InnerTube requests are signed with it.
bool isLoginComplete({required String url, required String cookie}) =>
    url.contains('youtube.com') && cookie.contains('SAPISID');
