/// Largest 64-bit integer (Kotlin's `Long.MAX_VALUE`).
const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;

/// Bounds a relative seek within the track; unknown durations (negative) have
/// no upper bound. Port of `playback/SeekButtonTarget.kt`.
int seekButtonTarget(int positionMs, int durationMs, int offsetMs) {
  final position = positionMs < 0 ? 0 : positionMs;
  final int target;
  if (offsetMs > 0 && position > _maxInt64 - offsetMs) {
    target = _maxInt64;
  } else {
    final t = position + offsetMs;
    target = t < 0 ? 0 : t;
  }
  return durationMs >= 0 && target > durationMs ? durationMs : target;
}
