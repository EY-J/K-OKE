import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../catalog/karaoke_query_expansion.dart';
import '../feasibility/youtube_video.dart';
import '../queue_wait_estimate.dart';
import 'youtube_result.dart';
import 'youtube_api_usage.dart';
import 'youtube_search_api.dart';

/// A session-only API result. Metadata screening is not human verification.
class LiveKaraokeResult {
  const LiveKaraokeResult({
    required this.videoId,
    required this.title,
    required this.description,
    required this.channelTitle,
    required this.searchQuery,
    required this.checkedAt,
    this.thumbnailUrl,
    this.durationMs,
  });

  final String videoId;
  final String title;
  final String description;
  final String channelTitle;
  final String searchQuery;
  final DateTime checkedAt;
  final String? thumbnailUrl;
  final int? durationMs;
}

abstract class LiveKaraokeAccess {
  Future<List<LiveKaraokeResult>> search(String query);
  Future<LiveKaraokeResult?> revalidate(LiveKaraokeResult result);
}

class LiveKaraokeSearch implements LiveKaraokeAccess {
  LiveKaraokeSearch({
    required this.searchApi,
    AndroidIdentityProvider? androidIdentity,
    Uri? detailsEndpoint,
    HttpClient Function()? clientFactory,
    DateTime Function()? clock,
    this.durationCache,
    this.cacheCapacity = 50,
    this.cacheTtl = const Duration(minutes: 15),
  }) : _androidIdentity = androidIdentity ?? installedAndroidIdentity,
       _detailsEndpoint =
           detailsEndpoint ??
           Uri.https('www.googleapis.com', '/youtube/v3/videos'),
       _clientFactory = clientFactory ?? HttpClient.new,
       _clock = clock ?? DateTime.now {
    if (cacheCapacity < 1 || cacheCapacity > 50) {
      throw RangeError.range(cacheCapacity, 1, 50, 'cacheCapacity');
    }
    if (cacheTtl <= Duration.zero || cacheTtl > const Duration(minutes: 15)) {
      throw ArgumentError.value(cacheTtl, 'cacheTtl');
    }
  }

  final YouTubeSearchApi searchApi;
  final QueueDurationCache? durationCache;
  final AndroidIdentityProvider _androidIdentity;
  final Uri _detailsEndpoint;
  final HttpClient Function() _clientFactory;
  final DateTime Function() _clock;
  final int cacheCapacity;
  final Duration cacheTtl;
  final LinkedHashMap<String, _CachedSearch> _cache = LinkedHashMap();
  final Map<String, Future<List<LiveKaraokeResult>>> _inFlight = {};

  @override
  Future<List<LiveKaraokeResult>> search(String query) async {
    // Request configuration is fixed for this service instance. Only the
    // query varies between calls; punctuation remains part of its key.
    final key = query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (key.isEmpty) return const [];
    final cached = _cache.remove(key);
    if (cached != null) {
      final age = _clock().toUtc().difference(cached.insertedAt);
      if (!age.isNegative && age < cacheTtl) {
        _cache[key] = cached; // Touch LRU without extending its TTL.
        YouTubeApiUsage.instance.recordCacheHit(YouTubeRequestSource.manualSearch);
        return List.of(cached.results);
      }
    }
    final existing = _inFlight[key];
    if (existing != null) {
      YouTubeApiUsage.instance.recordDeduplicated(YouTubeRequestSource.manualSearch);
      return List.of(await existing);
    }
    // Wait for a pending slot. This bounds active requests while allowing
    // callers for the same waiting query to coalesce when a slot opens.
    if (_inFlight.length >= cacheCapacity) {
      try {
        await _inFlight.values.first;
      } catch (_) {
        // A different query's failure must not fail this search.
      }
      await Future<void>.delayed(Duration.zero);
      return search(query);
    }
    YouTubeApiUsage.instance.recordCacheMiss(YouTubeRequestSource.manualSearch);
    final pending = _searchAndCache(key, query);
    _inFlight[key] = pending;
    try {
      return List.of(await pending);
    } finally {
      if (identical(_inFlight[key], pending)) _inFlight.remove(key);
    }
  }

  Future<List<LiveKaraokeResult>> _searchAndCache(
    String key,
    String query,
  ) async {
    final results = await _searchUncached(query);
    // Empty results may be transient. Never retain errors or partial failures.
    if (results.isNotEmpty) {
      _cache.remove(key);
      _cache[key] = _CachedSearch(List.unmodifiable(results), _clock().toUtc());
      if (_cache.length > cacheCapacity) _cache.remove(_cache.keys.first);
    }
    return results;
  }

  Future<List<LiveKaraokeResult>> _searchUncached(String query) async {
    if (YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos)) {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.quotaExceeded,
        'YouTube video details are temporarily unavailable.',
      );
    }
    final variants = karaokeDiscoveryQueries(query);
    if (variants.isEmpty) return const [];
    final seen = <String>{};
    final plausible = <YouTubeResult>[];
    // search.list is expensive. One query is enough for a full batch; try a
    // second for a thin batch, and use the remaining variants only if empty.
    for (var index = 0; index < variants.length; index++) {
      final hits = await searchApi.search(variants[index]);
      for (final hit in hits) {
        if (isStrictKaraokeMatch(
              hit.title,
              hit.description,
              query,
              channelTitle: hit.channelTitle,
            ) &&
            seen.add(hit.videoId)) {
          plausible.add(hit);
          if (plausible.length == 10) break;
        }
      }
      if (plausible.length >= 3 || (index >= 1 && plausible.isNotEmpty)) break;
    }
    if (plausible.isEmpty) return const [];
    final details = await _details(
      plausible.map((hit) => hit.videoId).toList(),
    );
    final checkedAt = _clock().toUtc();
    final results = [
      for (final hit in plausible)
        if (details[hit.videoId] case final current?)
          if (isStrictKaraokeMatch(
            current.title,
            current.description,
            query,
            channelTitle: current.channelTitle,
          ))
            LiveKaraokeResult(
              videoId: hit.videoId,
              title: current.title,
              description: current.description,
              channelTitle: current.channelTitle,
              thumbnailUrl: current.thumbnailUrl,
              durationMs: current.durationMs,
              searchQuery: query.trim(),
              checkedAt: checkedAt,
            ),
    ];
    for (final result in results) {
      if (result.durationMs case final duration?) {
        durationCache?.remember(result.videoId, duration, result.checkedAt);
      }
    }
    return results;
  }

  @override
  Future<LiveKaraokeResult?> revalidate(LiveKaraokeResult result) async {
    if (!isValidYouTubeVideoId(result.videoId) ||
        !isStrictKaraokeMatch(
          result.title,
          result.description,
          result.searchQuery,
          channelTitle: result.channelTitle,
        )) {
      return null;
    }
    final current = (await _details([result.videoId]))[result.videoId];
    if (current == null ||
        !isStrictKaraokeMatch(
          current.title,
          current.description,
          result.searchQuery,
          channelTitle: current.channelTitle,
        )) {
      return null;
    }
    final checkedAt = _clock().toUtc();
    if (current.durationMs case final duration?) {
      durationCache?.remember(result.videoId, duration, checkedAt);
    }
    return LiveKaraokeResult(
      videoId: result.videoId,
      title: current.title,
      description: current.description,
      channelTitle: current.channelTitle,
      thumbnailUrl: current.thumbnailUrl,
      durationMs: current.durationMs,
      searchQuery: result.searchQuery,
      checkedAt: checkedAt,
    );
  }

  Future<Map<String, YouTubeResult>> _details(List<String> ids) async {
    if (ids.isEmpty) return const {};
    if (YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos)) {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.quotaExceeded,
        'YouTube video details are temporarily unavailable.',
      );
    }
    if (searchApi.apiKey.trim().isEmpty) {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.missingKey,
        'YouTube search is not configured. Add YOUTUBE_API_KEY when building the app.',
      );
    }
    final identity = await _androidIdentity();
    final uri = _detailsEndpoint.replace(
      queryParameters: {
        'part': 'snippet,status,contentDetails',
        'id': ids.join(','),
        'key': searchApi.apiKey,
      },
    );
    final client = _clientFactory();
    try {
      YouTubeApiUsage.instance.recordRequest(
        YouTubeRequestKind.videos, YouTubeRequestSource.manualSearch,
      );
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 8));
      request.headers.set('X-Android-Package', identity.packageName);
      request.headers.set('X-Android-Cert', identity.certificateSha1);
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        final error = classifyYouTubeApiError(response.statusCode, body);
        observeYouTubeApiFailure(YouTubeRequestKind.videos, error);
        throw error;
      }
      return parseLiveVideoDetails(body, ids);
    } on TimeoutException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.timeout,
        'YouTube video details timed out.',
      );
    } on SocketException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.network,
        'Could not reach YouTube video details.',
      );
    } on IOException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.network,
        'Could not reach YouTube video details.',
      );
    } on FormatException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.invalidResponse,
        'YouTube returned invalid video details.',
      );
    } finally {
      client.close(force: true);
    }
  }
}

class _CachedSearch {
  const _CachedSearch(this.results, this.insertedAt);

  final List<LiveKaraokeResult> results;
  final DateTime insertedAt;
}

Map<String, YouTubeResult> parseLiveVideoDetails(
  String body,
  Iterable<String> requestedIds,
) {
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
    throw const FormatException('Missing video details items');
  }
  final requested = requestedIds.toSet();
  final found = <String, YouTubeResult>{};
  for (final item in decoded['items'] as List) {
    if (item is! Map<String, dynamic>) continue;
    final id = item['id'];
    final snippet = item['snippet'];
    final status = item['status'];
    if (id is! String ||
        !requested.contains(id) ||
        !isValidYouTubeVideoId(id) ||
        found.containsKey(id) ||
        snippet is! Map<String, dynamic> ||
        status is! Map<String, dynamic> ||
        status['privacyStatus'] != 'public' ||
        status['embeddable'] != true) {
      continue;
    }
    final restriction = item['contentDetails'] is Map<String, dynamic>
        ? (item['contentDetails'] as Map<String, dynamic>)['regionRestriction']
        : null;
    if (restriction is Map<String, dynamic>) {
      if (restriction['blocked'] is List &&
          (restriction['blocked'] as List).contains('PH')) {
        continue;
      }
      if (restriction['allowed'] is List &&
          !(restriction['allowed'] as List).contains('PH')) {
        continue;
      }
    }
    final title = snippet['title'];
    final channel = snippet['channelTitle'];
    if (title is! String ||
        title.trim().isEmpty ||
        channel is! String ||
        channel.trim().isEmpty) {
      continue;
    }
    String? thumbnail;
    final thumbs = snippet['thumbnails'];
    if (thumbs is Map<String, dynamic>) {
      for (final size in ['high', 'medium', 'default']) {
        final value = thumbs[size];
        if (value is Map<String, dynamic> &&
            value['url'] is String &&
            Uri.tryParse(value['url'] as String)?.scheme == 'https') {
          thumbnail = value['url'] as String;
          break;
        }
      }
    }
    found[id] = YouTubeResult(
      videoId: id,
      title: title,
      description: snippet['description'] is String
          ? snippet['description'] as String
          : '',
      channelTitle: channel,
      thumbnailUrl: thumbnail,
      durationMs: item['contentDetails'] is Map<String, dynamic>
          ? parseYouTubeDuration(
              (item['contentDetails'] as Map<String, dynamic>)['duration'],
            )
          : null,
    );
  }
  return found;
}

/// Conservative metadata screen; a true value does not verify the contents.
bool isStrictKaraokeMatch(
  String title,
  String description,
  String query, {
  String channelTitle = '',
}) {
  final words = RegExp(r'[a-z0-9]+')
      .allMatches(query.toLowerCase())
      .map((match) => match.group(0)!)
      .where(
        (word) => !const {
          'karaoke',
          'videoke',
          'instrumental',
          'minus',
          'one',
          'sing',
          'along',
          'backing',
          'track',
        }.contains(word),
      )
      .toList();
  if (words.isEmpty) return false;
  final normalizedTitle = title.toLowerCase();
  final titleWords = RegExp(r'[a-z0-9]+')
      .allMatches(normalizedTitle)
      .map((match) => match.group(0)!)
      .toSet();
  if (!words.every(titleWords.contains)) return false;
  if (RegExp(
    r'\b(official\s+(music\s+)?video|official\s+audio|official\s+lyric(s)?\s+video|music\s+video|lyric(s)?\s+video|live|concert|reaction|tutorial|lesson|full\s+album|compilation|medley|playlist|vocal\s+cover|singing\s+cover|cover\s+song)\b',
    caseSensitive: false,
  ).hasMatch(title)) {
    return false;
  }
  if (RegExp(
    r'\b(reaction|music news|live performance|vlog)\b',
    caseSensitive: false,
  ).hasMatch(channelTitle)) {
    return false;
  }
  // The result title itself must identify a karaoke rendition. Description
  // and channel are supporting metadata only, never a substitute.
  if (!RegExp(
    r'\b(karaoke|videoke|minus[ -]?one)\b',
    caseSensitive: false,
  ).hasMatch(title)) {
    return false;
  }
  if (RegExp(
    r'\b(no karaoke|not karaoke|with lead vocals|official music video|official audio|vocal cover)\b',
    caseSensitive: false,
  ).hasMatch('$title $description')) {
    return false;
  }
  return true;
}
