import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'feasibility/shared_session.dart';
import 'songbook/youtube_search_api.dart';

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
  if (!connected || playback.status == 'error' ||
      playback.status == 'interrupted' ||
      playback.status == 'autoplay_blocked') {
    return 'Estimate unavailable';
  }
  if (playback.title != null && playback.status != 'playing' &&
      playback.status != 'paused') {
    return 'Calculating estimate…';
  }
  final wait = estimatedWaitMs(queue: queue, targetId: targetId,
    playback: playback, durations: durations, now: now);
  if (wait == null) return 'Estimate unavailable';
  final minutes = max(1, (wait / 60000).ceil());
  if (playback.status == 'paused') {
    return 'Paused · about $minutes min after resume';
  }
  if (wait == 0) return 'Up next';
  return 'Est. wait: about $minutes min';
}

typedef QueueDurationLookup = Future<Map<String, int>> Function(List<String> videoIds);

/// One videos.list batch for missing queue IDs; no polling or queue mutation.
class YouTubeQueueDurationLookup {
  YouTubeQueueDurationLookup({
    this.apiKey = const String.fromEnvironment('YOUTUBE_API_KEY'),
    AndroidIdentityProvider? androidIdentity,
    HttpClient Function()? clientFactory,
  }) : _identity = androidIdentity ?? installedAndroidIdentity,
       _clientFactory = clientFactory ?? HttpClient.new;

  final String apiKey;
  final AndroidIdentityProvider _identity;
  final HttpClient Function() _clientFactory;

  Future<Map<String, int>> call(List<String> videoIds) async {
    final ids = videoIds.toSet().where((id) =>
      RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)).take(50).toList();
    if (apiKey.isEmpty || ids.isEmpty) return const {};
    final identity = await _identity();
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/videos', {
      'part': 'contentDetails', 'id': ids.join(','), 'key': apiKey,
    });
    final client = _clientFactory();
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      request.headers.set('X-Android-Package', identity.packageName);
      request.headers.set('X-Android-Cert', identity.certificateSha1);
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return const {};
      final body = await response.transform(utf8.decoder).join()
        .timeout(const Duration(seconds: 8));
      return parseQueueDurations(body, ids);
    } catch (_) {
      return const {};
    } finally {
      client.close(force: true);
    }
  }
}

Map<String, int> parseQueueDurations(String body, Iterable<String> requestedIds) {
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
  if (match == null || match.group(0) == 'P' || match.group(0) == 'PT') return null;
  final parts = [for (var i = 1; i <= 4; i++) int.tryParse(match.group(i) ?? '') ?? 0];
  final seconds = parts[0] * 86400 + parts[1] * 3600 + parts[2] * 60 + parts[3];
  if (seconds <= 0 || seconds > 24 * 3600) return null;
  return seconds * 1000;
}
