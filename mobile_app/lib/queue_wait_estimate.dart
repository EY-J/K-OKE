import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'feasibility/shared_session.dart';
import 'songbook/youtube_search_api.dart';
import 'songbook/youtube_api_usage.dart';

/// A missing duration is unknown, never a guessed average song length.
int? estimatedWaitMs({
  required List<SharedQueueItem> queue,
  required String targetId,
  required SharedPlaybackView playback,
  required Map<String, int> durations,
  required DateTime now,
}) {
  final index = queue.indexWhere((item) => item.id == targetId);
  if (index < 0) return null;
  var total = 0;
  if (playback.title != null) {
    if (playback.durationMs <= 0 || playback.positionMs > playback.durationMs) {
      return null;
    }
    var position = playback.positionMs;
    if (playback.status == 'playing' && playback.observedAt != null) {
      final elapsed = now.difference(playback.observedAt!).inMilliseconds;
      // An old snapshot must never keep counting down indefinitely.
      if (elapsed > 90 * 1000) return null;
      position += max(0, elapsed);
    }
    total += max(0, playback.durationMs - position);
  }
  for (final item in queue.take(index)) {
    final duration = durations[item.videoId];
    if (duration == null || duration <= 0) return null;
    total += duration;
  }
  return total;
}

String queueWaitLabel({
  required List<SharedQueueItem> queue,
  required String targetId,
  required SharedPlaybackView playback,
  required Map<String, int> durations,
  required DateTime now,
  required bool connected,
}) {
  if (!connected ||
      playback.status == 'error' ||
      playback.status == 'interrupted' ||
      playback.status == 'autoplay_blocked') {
    return 'Estimate unavailable';
  }
  if (playback.title != null &&
      playback.status != 'playing' &&
      playback.status != 'paused') {
    return 'Calculating estimate…';
  }
  final wait = estimatedWaitMs(
    queue: queue,
    targetId: targetId,
    playback: playback,
    durations: durations,
    now: now,
  );
  if (wait == null) return 'Estimate unavailable';
  final minutes = max(1, (wait / 60000).ceil());
  if (playback.status == 'paused') {
    return 'Paused · about $minutes min after resume';
  }
  if (wait == 0) return 'Up next';
  return 'Est. wait: about $minutes min';
}

typedef QueueDurationLookup = Future<Map<String, int>> Function(
  List<String> videoIds,
);

class QueueVideoDuration {
  const QueueVideoDuration(this.durationMs, this.fetchedAt);

  final int durationMs;
  final DateTime fetchedAt;
}

/// Process-local duration reuse; the TV queue remains the source of ordering.
class QueueDurationCache {
  QueueDurationCache({
    QueueDurationLookup? lookup,
    DateTime Function()? clock,
    this.maxEntries = 500,
  }) : _lookup = lookup ?? YouTubeQueueDurationLookup().call,
       _clock = clock ?? DateTime.now {
    if (maxEntries < 1 || maxEntries > 500) {
      throw RangeError.range(maxEntries, 1, 500, 'maxEntries');
    }
  }

  static const ttl = Duration(hours: 24);
  static final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');
  final QueueDurationLookup _lookup;
  final DateTime Function() _clock;
  final int maxEntries;
  final LinkedHashMap<String, QueueVideoDuration> _entries = LinkedHashMap();
  final Map<String, Future<void>> _inFlight = {};

  QueueVideoDuration? metadataFor(String videoId) {
    final entry = _entries.remove(videoId);
    if (entry == null) return null;
    final age = _clock().toUtc().difference(entry.fetchedAt);
    if (age.isNegative || age >= ttl) return null;
    _entries[videoId] = entry; // LRU touch, without changing retrieval time.
    return entry;
  }

  Map<String, int> currentDurations(Iterable<String> ids) => {
    for (final id in ids)
      if (metadataFor(id) case final entry?) id: entry.durationMs,
  };

  void remember(String videoId, int durationMs, DateTime fetchedAt) {
    if (!_videoId.hasMatch(videoId) ||
        durationMs <= 0 ||
        durationMs > const Duration(hours: 24).inMilliseconds) {
      return;
    }
    final retrieved = fetchedAt.toUtc();
    final age = _clock().toUtc().difference(retrieved);
    if (age.isNegative || age >= ttl) return;
    final previous = metadataFor(videoId);
    if (previous != null && !retrieved.isAfter(previous.fetchedAt)) return;
    _entries.remove(videoId);
    _entries[videoId] = QueueVideoDuration(durationMs, retrieved);
    if (_entries.length > maxEntries) _entries.remove(_entries.keys.first);
  }

  Future<Map<String, int>> lookup(List<String> videoIds) async {
    final ids = videoIds.toSet().where(_videoId.hasMatch).take(500).toList();
    final waiting = <Future<void>>[];
    final missing = <String>[];
    for (final id in ids) {
      if (metadataFor(id) != null) {
        YouTubeApiUsage.instance.recordCacheHit(YouTubeRequestSource.queueDuration);
        continue;
      }
      YouTubeApiUsage.instance.recordCacheMiss(YouTubeRequestSource.queueDuration);
      final pending = _inFlight[id];
      if (pending != null) {
        YouTubeApiUsage.instance.recordDeduplicated(
          YouTubeRequestSource.queueDuration,
        );
        waiting.add(pending);
      } else {
        missing.add(id);
      }
    }
    for (var start = 0; start < missing.length; start += 50) {
      final batch = missing.skip(start).take(50).toList();
      while (_inFlight.length + batch.length > 500) {
        await _inFlight.values.first;
      }
      final fresh = <String>[];
      for (final id in batch) {
        if (metadataFor(id) != null) continue;
        final pending = _inFlight[id];
        if (pending != null) {
          YouTubeApiUsage.instance.recordDeduplicated(
            YouTubeRequestSource.queueDuration,
          );
          waiting.add(pending);
        } else {
          fresh.add(id);
        }
      }
      if (fresh.isEmpty) continue;
      final done = Completer<void>();
      for (final id in fresh) {
        _inFlight[id] = done.future;
      }
      waiting.add(_fetchBatch(fresh, done));
    }
    await Future.wait(waiting);
    return currentDurations(ids);
  }

  Future<void> _fetchBatch(List<String> ids, Completer<void> done) async {
    try {
      final found = await _lookup(ids);
      final fetchedAt = _clock().toUtc();
      for (final id in ids) {
        final duration = found[id];
        if (duration != null) remember(id, duration, fetchedAt);
      }
    } catch (_) {
      // Missing duration remains unknown and can be retried later.
    } finally {
      for (final id in ids) {
        _inFlight.remove(id);
      }
      done.complete();
    }
  }
}

/// One videos.list batch for missing queue IDs; no polling or queue mutation.
class YouTubeQueueDurationLookup {
  YouTubeQueueDurationLookup({
    this.apiKey = const String.fromEnvironment('YOUTUBE_API_KEY'),
    AndroidIdentityProvider? androidIdentity,
    HttpClient Function()? clientFactory,
    Uri? endpoint,
  }) : _identity = androidIdentity ?? installedAndroidIdentity,
       _clientFactory = clientFactory ?? HttpClient.new,
       _endpoint =
           endpoint ?? Uri.https('www.googleapis.com', '/youtube/v3/videos');

  final String apiKey;
  final AndroidIdentityProvider _identity;
  final HttpClient Function() _clientFactory;
  final Uri _endpoint;

  Future<Map<String, int>> call(List<String> videoIds) async {
    final ids = videoIds
        .toSet()
        .where((id) => RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id))
        .take(50)
        .toList();
    if (apiKey.isEmpty || ids.isEmpty ||
        YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos)) {
      return const {};
    }
    final identity = await _identity();
    final uri = _endpoint.replace(
      queryParameters: {
        'part': 'contentDetails',
        'id': ids.join(','),
        'key': apiKey,
      },
    );
    final client = _clientFactory();
    try {
      YouTubeApiUsage.instance.recordRequest(
        YouTubeRequestKind.videos, YouTubeRequestSource.queueDuration,
      );
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 8));
      request.headers.set('X-Android-Package', identity.packageName);
      request.headers.set('X-Android-Cert', identity.certificateSha1);
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode != 200) return const {};
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      return parseQueueDurations(body, ids);
    } catch (_) {
      return const {};
    } finally {
      client.close(force: true);
    }
  }
}

Map<String, int> parseQueueDurations(
  String body,
  Iterable<String> requestedIds,
) {
  final source = jsonDecode(body);
  if (source is! Map || source['items'] is! List) return const {};
  final requested = requestedIds.toSet();
  final result = <String, int>{};
  for (final raw in source['items'] as List) {
    if (raw is! Map) continue;
    final id = raw['id'];
    final details = raw['contentDetails'];
    if (id is! String || !requested.contains(id) || details is! Map) continue;
    final duration = parseYouTubeDuration(details['duration']);
    if (duration != null) result[id] = duration;
  }
  return result;
}

int? parseYouTubeDuration(Object? raw) {
  if (raw is! String) return null;
  final match = RegExp(r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$')
      .firstMatch(raw);
  if (match == null || match.group(0) == 'P' || match.group(0) == 'PT') {
    return null;
  }
  final parts = [
    for (var i = 1; i <= 4; i++) int.tryParse(match.group(i) ?? '') ?? 0,
  ];
  final seconds = parts[0] * 86400 + parts[1] * 3600 + parts[2] * 60 + parts[3];
  if (seconds <= 0 || seconds > 24 * 3600) return null;
  return seconds * 1000;
}
