/// Process-local observations only. These counters cannot measure the Google
/// Cloud project's remaining quota or requests from other devices.
enum YouTubeRequestSource {
  manualSearch,
  discover,
  trending,
  queueDuration,
  metadataRefresh,
}

enum YouTubeRequestKind { search, videos }

class YouTubeApiUsage {
  YouTubeApiUsage._();

  static final instance = YouTubeApiUsage._();
  static const _maximum = 1000000;
  final Map<String, int> _counts = {};
  final Map<YouTubeRequestKind, DateTime> _blockedUntil = {};

  Map<String, int> get snapshot => Map.unmodifiable(_counts);

  void recordRequest(YouTubeRequestKind kind, YouTubeRequestSource source) {
    _increment('${kind.name}.attempts');
    _increment('${source.name}.attempts');
  }

  void recordCacheHit(YouTubeRequestSource source) =>
      _increment('${source.name}.cacheHits');
  void recordCacheMiss(YouTubeRequestSource source) =>
      _increment('${source.name}.cacheMisses');
  void recordDeduplicated(YouTubeRequestSource source) =>
      _increment('${source.name}.deduplicated');
  void recordRetry(YouTubeRequestSource source) =>
      _increment('${source.name}.retries');
  void recordQuotaResponse(YouTubeRequestKind kind) =>
      _increment('${kind.name}.quotaResponses');

  bool isBlocked(YouTubeRequestKind kind, {DateTime? now}) {
    final until = _blockedUntil[kind];
    return until != null && (now ?? DateTime.now().toUtc()).toUtc().isBefore(until);
  }

  void blockDaily(YouTubeRequestKind kind, {DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    _blockedUntil[kind] = nextPacificMidnightUtc(current);
  }

  void blockTemporarily(YouTubeRequestKind kind, Duration delay, {DateTime? now}) {
    _blockedUntil[kind] = (now ?? DateTime.now()).toUtc().add(delay);
  }

  void _increment(String name) {
    final current = _counts[name] ?? 0;
    if (current < _maximum) _counts[name] = current + 1;
  }

  /// For isolated tests only; never persisted or transmitted.
  void resetForTest() {
    _counts.clear();
    _blockedUntil.clear();
  }
}

/// YouTube's daily quota resets at midnight Pacific Time, including DST.
DateTime nextPacificMidnightUtc(DateTime now) {
  final utc = now.toUtc();
  final local = utc.add(Duration(hours: _pacificOffsetHours(utc)));
  final nextLocal = DateTime.utc(local.year, local.month, local.day + 1);
  for (final hours in [7, 8]) {
    final candidate = nextLocal.add(Duration(hours: hours));
    if (_pacificOffsetHours(candidate) == -hours && candidate.isAfter(utc)) {
      return candidate;
    }
  }
  throw StateError('Could not determine Pacific quota reset');
}

int _pacificOffsetHours(DateTime utc) {
  final year = utc.year;
  // US daylight time starts on March's second Sunday at 10:00 UTC and ends
  // on November's first Sunday at 09:00 UTC.
  final marchFirst = DateTime.utc(year, 3, 1);
  final firstMarchSunday = 1 + (7 - marchFirst.weekday) % 7;
  final novemberFirst = DateTime.utc(year, 11, 1);
  final firstNovemberSunday = 1 + (7 - novemberFirst.weekday) % 7;
  final start = DateTime.utc(year, 3, firstMarchSunday + 7, 10);
  final end = DateTime.utc(year, 11, firstNovemberSunday, 9);
  return !utc.isBefore(start) && utc.isBefore(end) ? -7 : -8;
}
