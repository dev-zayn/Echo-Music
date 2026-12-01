import 'package:echo_music/ui/screens/login_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isAllowedLoginHost', () {
    test('Google and YouTube domains, any country, are allowed', () {
      for (final host in [
        'accounts.google.com',
        'google.com',
        'accounts.google.co.in',
        'myaccount.google.de',
        'www.google.com.br',
        'music.youtube.com',
        'accounts.youtube.com',
        'ssl.gstatic.com',
        'lh3.googleusercontent.com',
        'content-autofill.googleapis.com',
        'rr1---sn-abc.googlevideo.com',
        'g.co',
        'ACCOUNTS.GOOGLE.COM',
      ]) {
        expect(isAllowedLoginHost(host), isTrue, reason: host);
      }
    });

    test('other hosts are not', () {
      for (final host in [
        '',
        'example.com',
        'notgoogle.com',
        'evilgoogle.com',
        'youtube-nocookie.example',
        'g.co.example.com',
        'google.com.evil.example',
        'accounts.google.co.evil.example',
      ]) {
        expect(isAllowedLoginHost(host), isFalse, reason: host);
      }
    });
  });

  group('loginNavigationFor', () {
    LoginNavigation nav(String url, {bool main = true}) =>
        loginNavigationFor(Uri.parse(url), isMainFrame: main);

    test('Google sign-in pages load in the WebView', () {
      expect(
        nav('https://accounts.google.com/v3/signin/challenge/totp'),
        LoginNavigation.allow,
      );
      expect(nav('https://music.youtube.com/'), LoginNavigation.allow);
    });

    test('outside pages open in the browser', () {
      expect(nav('https://example.com/help'), LoginNavigation.openExternally);
    });

    test('frames inside the page always load', () {
      expect(
        nav('https://www.recaptcha.net/recaptcha/api2/anchor', main: false),
        LoginNavigation.allow,
      );
    });

    test('app links go to the system instead of an error page', () {
      expect(
        nav('intent://open#Intent;scheme=googleapp;end'),
        LoginNavigation.openExternally,
      );
      expect(nav('market://details?id=x'), LoginNavigation.openExternally);
      // Not from a frame, without the user asking.
      expect(nav('intent://open', main: false), LoginNavigation.cancel);
    });

    test('in-page schemes are left to the WebView', () {
      expect(nav('about:blank'), LoginNavigation.allow);
      expect(nav('data:text/html,hi'), LoginNavigation.allow);
      expect(nav('javascript:void(0)'), LoginNavigation.allow);
      expect(
        loginNavigationFor(null, isMainFrame: true),
        LoginNavigation.allow,
      );
    });
  });

  group('isLoginComplete', () {
    const signedIn = 'SID=a; HSID=b; SAPISID=c; __Secure-3PAPISID=c';

    test('music.youtube.com with the session cookie', () {
      expect(
        isLoginComplete(url: 'https://music.youtube.com/', cookie: signedIn),
        isTrue,
      );
    });

    test('another YouTube page, or a Google page heading back to one', () {
      expect(
        isLoginComplete(url: 'https://www.youtube.com/', cookie: signedIn),
        isTrue,
      );
      expect(
        isLoginComplete(
          url: 'https://gds.google.com/web/recoveryoptions?continue=https%3A%2F%2Fmusic.youtube.com',
          cookie: signedIn,
        ),
        isTrue,
      );
    });

    test('not without SAPISID', () {
      expect(
        isLoginComplete(
          url: 'https://music.youtube.com/',
          cookie: 'VISITOR_INFO1_LIVE=x; __Secure-3PSID=y; LOGIN_INFO=z',
        ),
        isFalse,
      );
      expect(
        isLoginComplete(url: 'https://music.youtube.com/', cookie: ''),
        isFalse,
      );
    });

    test('not on a page unrelated to YouTube', () {
      expect(
        isLoginComplete(url: 'https://accounts.google.com/', cookie: signedIn),
        isFalse,
      );
    });
  });

  group('effectiveLoginCookie', () {
    test("music.youtube.com's cookie comes first", () {
      expect(
        effectiveLoginCookie(
          musicCookie: 'SAPISID=m',
          pageCookie: 'SAPISID=p',
          pageUrl: 'https://www.youtube.com/',
        ),
        'SAPISID=m',
      );
    });

    test("else the open YouTube page's", () {
      expect(
        effectiveLoginCookie(
          musicCookie: '',
          pageCookie: 'SAPISID=p',
          pageUrl: 'https://www.youtube.com/',
        ),
        'SAPISID=p',
      );
    });

    test("never a Google page's", () {
      expect(
        effectiveLoginCookie(
          musicCookie: '',
          pageCookie: 'SAPISID=g',
          pageUrl:
              'https://accounts.google.com/?continue=https://music.youtube.com',
        ),
        '',
      );
    });
  });
}
