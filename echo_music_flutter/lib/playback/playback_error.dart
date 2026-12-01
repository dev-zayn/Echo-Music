/// Playback-error helpers: port of the HTTP-status handling in
/// `MusicService.onPlayerError` / `handleRateLimitedError` and of the message
/// wording in `ui/player/PlaybackError.kt`.
library;

final _httpStatusRegex = RegExp(r'(?:Response code|HTTP)\D{0,2}(\d{3})');

/// The HTTP status a player or stream error message mentions, if any.
int? httpStatusOf(String message) =>
    int.tryParse(_httpStatusRegex.firstMatch(message)?.group(1) ?? '');

/// 429 Too Many Requests / 503 Service Unavailable: the stream host pacing
/// us, not a broken track. The URL keeps working once the window passes.
bool isRateLimitedStatus(int? status) => status == 429 || status == 503;

/// True when [message] describes host pacing (429/503).
bool isRateLimitedMessage(String message) =>
    isRateLimitedStatus(httpStatusOf(message)) ||
    message.toLowerCase().contains('too many requests') ||
    message.toLowerCase().contains('service unavailable');

/// 429/503 retries for one song before it counts as failed.
const maxRateLimitRetries = 4;

/// Base wait before retrying a paced song.
const rateLimitBackoff = Duration(seconds: 3);

/// How long prefetching stays off after the host paced us.
const rateLimitCooldown = Duration(minutes: 2);

/// Wait before rate-limit retry number [attempt] (1-based): 3 s, 6 s, 9 s,
/// 12 s, like `RATE_LIMIT_BACKOFF_MS * attempts` in MusicService.kt. Null once
/// the song has used its [maxRateLimitRetries] and should count as failed.
Duration? rateLimitRetryDelay(int attempt) {
  if (attempt < 1 || attempt > maxRateLimitRetries) return null;
  return rateLimitBackoff * attempt;
}

/// User-facing text for a playback error. The HTTP status says what actually
/// happened: 429/5xx is the streaming host pacing requests and 403 is usually
/// an expired link, so neither is worded as "age-restricted".
String describePlaybackError(String raw) {
  final lower = raw.toLowerCase();
  final status = httpStatusOf(raw);
  final serverBusy =
      status == 429 ||
      (status != null && status >= 500) ||
      lower.contains('too many requests') ||
      lower.contains('service unavailable');
  final ageRestricted =
      !serverBusy &&
      (lower.contains('confirm your age') ||
          lower.contains('login_required') ||
          lower.contains('age-restricted') ||
          lower.contains('age restricted'));
  final networkError =
      lower.contains('sockettimeoutexception') ||
      lower.contains('connectexception') ||
      lower.contains('unknownhostexception') ||
      lower.contains('socketexception') ||
      lower.contains('connection timed out') ||
      lower.contains('network connection was lost') ||
      lower.contains('internet connection appears to be offline');
  if (serverBusy) {
    return 'The streaming server is busy (HTTP ${status ?? 429}). Tap Retry '
        'in a few seconds: the track itself is fine.';
  }
  if (ageRestricted) {
    return 'This track is unplayable or age-restricted on YouTube Music. '
        'We are working on fixing this issue.';
  }
  if (networkError) {
    return 'Connection timed out while loading audio stream. Please check '
        'your internet connection or tap Retry.';
  }
  if (status == 403) {
    return 'The stream link expired (HTTP 403). Tap Retry to load a fresh one.';
  }
  return raw;
}
