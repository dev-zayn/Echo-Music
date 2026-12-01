import 'package:echo_music/playback/seek_button_target.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirrors upstream `SeekButtonTargetTest.kt`.
void main() {
  test('seeks in both directions', () {
    expect(seekButtonTarget(25000, 60000, 10000), 35000);
    expect(seekButtonTarget(25000, 60000, -10000), 15000);
  });

  test('clamps at track boundaries', () {
    expect(seekButtonTarget(3000, 60000, -10000), 0);
    expect(seekButtonTarget(55000, 60000, 10000), 60000);
    expect(seekButtonTarget(0, 0, 10000), 0);
  });

  test('handles unknown duration and invalid position', () {
    expect(seekButtonTarget(25000, -9223372036854775807, 10000), 35000);
    expect(seekButtonTarget(-1, -1, -10000), 0);
  });

  test('avoids overflow', () {
    const max = 0x7FFFFFFFFFFFFFFF;
    expect(seekButtonTarget(max - 5, -1, 10000), max);
  });
}
