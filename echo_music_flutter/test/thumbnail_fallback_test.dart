import 'package:echo_music/ui/components/thumbnail.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = 'https://i.ytimg.com/vi/abc123';

  group('ytimgFallbackUrl', () {
    test('walks maxresdefault/sddefault -> hq720 -> hqdefault', () {
      expect(ytimgFallbackUrl('$base/maxresdefault.jpg'), '$base/hq720.jpg');
      expect(ytimgFallbackUrl('$base/sddefault.jpg'), '$base/hq720.jpg');
      expect(ytimgFallbackUrl('$base/hq720.jpg'), '$base/hqdefault.jpg');
      expect(ytimgFallbackUrl('$base/hqdefault.jpg'), isNull);
    });

    test('drops the query string', () {
      expect(
        ytimgFallbackUrl('$base/maxresdefault.jpg?sqp=-oay&rs=AOn4'),
        '$base/hq720.jpg',
      );
    });

    test('ignores other hosts', () {
      expect(
        ytimgFallbackUrl('https://lh3.googleusercontent.com/x=w544-h544'),
        isNull,
      );
    });
  });

  group('ytimgResize', () {
    test('1200 px and up asks for maxresdefault, smaller for hqdefault', () {
      expect(
        ytimgResize('$base/hqdefault.jpg?sqp=x', 1200),
        '$base/maxresdefault.jpg?sqp=x',
      );
      expect(ytimgResize('$base/hq720.jpg', 1200), '$base/maxresdefault.jpg');
      expect(
        ytimgResize('$base/maxresdefault.jpg', 544),
        '$base/hqdefault.jpg',
      );
      expect(ytimgResize('$base/sddefault.jpg', 224), '$base/hqdefault.jpg');
    });

    test('leaves non-ytimg URLs alone', () {
      const url = 'https://lh3.googleusercontent.com/x=w1200-h1200-l90-rj';
      expect(ytimgResize(url, 1200), url);
    });
  });

  test('only a 404 triggers the fallback', () {
    expect(isImageNotFound(const HttpExceptionWithStatus(404, 'nf')), isTrue);
    expect(isImageNotFound(const HttpExceptionWithStatus(500, 'err')), false);
    expect(isImageNotFound(Exception('timeout')), isFalse);
    expect(ytimgMaxFallbackSteps, 2);
  });
}
