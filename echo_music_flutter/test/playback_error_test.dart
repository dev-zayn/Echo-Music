import 'package:echo_music/playback/playback_error.dart';
import 'package:echo_music/stream/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('httpStatusOf', () {
    test('reads ExoPlayer and HTTP style messages', () {
      expect(httpStatusOf('Response code: 429'), 429);
      expect(httpStatusOf('HTTP 503 Service Unavailable'), 503);
      expect(httpStatusOf('Source error, HTTP: 403'), 403);
      expect(httpStatusOf('The operation could not be completed'), isNull);
    });
  });

  group('rate limiting', () {
    test('429 and 503 are host pacing, other codes are not', () {
      expect(isRateLimitedMessage('Response code: 429'), isTrue);
      expect(isRateLimitedMessage('HTTP 503'), isTrue);
      expect(isRateLimitedMessage('HTTP error 429 Too Many Requests'), isTrue);
      expect(isRateLimitedMessage('Response code: 403'), isFalse);
      expect(isRateLimitedMessage('Response code: 500'), isFalse);
    });

    test('the resolver exception reads as rate limited', () {
      expect(isRateLimitedMessage('${StreamRateLimitedException(429)}'), true);
      expect(isRateLimitedMessage('${StreamRateLimitedException(503)}'), true);
    });

    test('backoff waits 3, 6, 9, 12 s then gives up', () {
      expect(
        [for (var i = 1; i <= 4; i++) rateLimitRetryDelay(i)!.inSeconds],
        [3, 6, 9, 12],
      );
      expect(rateLimitRetryDelay(5), isNull);
      expect(rateLimitRetryDelay(0), isNull);
    });
  });

  group('describePlaybackError', () {
    test('server busy is never worded as age-restricted', () {
      final m = describePlaybackError('Response code: 429');
      expect(m, contains('busy (HTTP 429)'));
      expect(m, isNot(contains('age-restricted')));
      expect(
        describePlaybackError('${StreamRateLimitedException(503)}'),
        contains('HTTP 503'),
      );
    });

    test('age and login requirements', () {
      expect(
        describePlaybackError(
          'StreamResolveException: VISIONOS: LOGIN_REQUIRED Sign in to '
          'confirm your age',
        ),
        contains('age-restricted'),
      );
      // "age" alone (e.g. in "page") no longer counts.
      expect(describePlaybackError('page reload failed'), 'page reload failed');
    });

    test('expired link and network errors', () {
      expect(
        describePlaybackError('Response code: 403'),
        contains('link expired (HTTP 403)'),
      );
      expect(
        describePlaybackError('SocketException: Failed host lookup'),
        contains('check your internet connection'),
      );
    });
  });
}
