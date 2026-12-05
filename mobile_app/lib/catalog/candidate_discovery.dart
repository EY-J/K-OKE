import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'catalog_models.dart';
import 'catalog_repository.dart';
import 'karaoke_query_expansion.dart';
import '../songbook/youtube_result.dart';
import '../songbook/youtube_search_api.dart';

/// Debug review discovery. These records never enter the public catalog.
class CandidateDiscovery {
  CandidateDiscovery({
    required this.searchApi,
    required this.catalog,
    AndroidIdentityProvider? androidIdentity,
    Uri? detailsEndpoint,
    HttpClient Function()? clientFactory,
  }) : _androidIdentity = androidIdentity ?? installedAndroidIdentity,
       _detailsEndpoint =
           detailsEndpoint ??
           Uri.https('www.googleapis.com', '/youtube/v3/videos'),
       _clientFactory = clientFactory ?? HttpClient.new;

  final YouTubeSearchApi searchApi;
  final CatalogRepository catalog;
  final AndroidIdentityProvider _androidIdentity;
  final Uri _detailsEndpoint;
  final HttpClient Function() _clientFactory;

  /// Manual fallback for metadata observed in the already installed Data API
  /// build. This records a private candidate without asserting API details.
  Future<DiscoveryCandidate> recordObservedCandidate({
    required String videoId,
    required String title,
    required String channel,
  }) async {
    final existing = await catalog.database.query(
      'discovery_candidate',
      columns: ['review_state'],
      where: 'video_id = ?',
      whereArgs: [videoId.trim()],
    );
    if (existing.isNotEmpty && existing.single['review_state'] != 'pending') {
      throw StateError('This video already has a review decision.');
    }
    final candidate = DiscoveryCandidate(
      videoId: videoId.trim(),
      originalTitle: title.trim(),
      description:
          'Developer-observed search result; videos.list details pending.',
      channelTitle: channel.trim(),
      discoveredAt: DateTime.now().toUtc(),
    );
    await catalog.recordCandidate(candidate);
    return candidate;
  }

  Future<List<DiscoveryCandidate>> searchPilot(String query) async {
    final queries = karaokeDiscoveryQueries(query);
    if (queries.isEmpty) return const [];
    final seen = <String>{};
    final plausible = <YouTubeResult>[];
    // search.list is costly. Stop once the review batch is full; a reviewer
    // can run a narrower qualified query if the first batch is unsuitable.
    for (final searchQuery in queries) {
      final hits = await searchApi.search(searchQuery);
      for (final hit in hits) {
        if (!isPotentialKaraokeMetadata(hit.title, hit.description) ||
            !seen.add(hit.videoId)) {
          continue;
        }
        plausible.add(hit);
        if (plausible.length == 10) break;
      }
      if (plausible.length == 10) break;
    }
    return _lookupAndRecord(plausible);
  }

  Future<List<DiscoveryCandidate>> checkExactIds(Iterable<String> ids) async {
    final valid = ids
        .where((id) => RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id))
        .toSet();
    if (valid.isEmpty) return const [];
    return _lookupAndRecord([
      for (final id in valid)
        YouTubeResult(
          videoId: id,
          title: '',
          description: '',
          channelTitle: '',
        ),
    ]);
  }

  Future<List<DiscoveryCandidate>> _lookupAndRecord(
    List<YouTubeResult> hits,
  ) async {
    if (hits.isEmpty) return const [];
    if (searchApi.apiKey.trim().isEmpty) {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.missingKey,
        'YouTube Data API key is not configured for this debug build.',
      );
    }
    final ids = hits.map((hit) => hit.videoId).toSet().take(10).toList();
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
        throw YouTubeSearchException(
          YouTubeSearchFailure.http,
          'YouTube video details failed (HTTP ${response.statusCode}).',
        );
      }
      final candidates = parsePilotVideoDetails(
        body,
        ids,
        DateTime.now().toUtc(),
      );
      final pending = <DiscoveryCandidate>[];
      for (final candidate in candidates) {
        final existing = await catalog.database.query(
          'discovery_candidate',
          columns: ['review_state'],
          where: 'video_id = ?',
          whereArgs: [candidate.videoId],
          limit: 1,
        );
        if (existing.isNotEmpty &&
            existing.single['review_state'] != 'pending') {
          continue;
        }
        await catalog.recordCandidate(candidate);
        pending.add(candidate);
      }
      return pending;
    } on TimeoutException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.timeout,
        'YouTube video details timed out.',
      );
    } on SocketException {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.network,
        'YouTube video details could not reach the network.',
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

/// Metadata checks only. A returned item still requires human playback review.
List<DiscoveryCandidate> parsePilotVideoDetails(
  String body,
  Iterable<String> requestedIds,
  DateTime checkedAt,
) {
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
    throw const FormatException('Missing video details items');
  }
  final requested = requestedIds.toSet();
  final seen = <String>{};
  final candidates = <DiscoveryCandidate>[];
  for (final item in decoded['items'] as List) {
    if (item is! Map<String, dynamic>) continue;
    final id = item['id'];
    final snippet = item['snippet'];
    final status = item['status'];
    final content = item['contentDetails'];
    if (id is! String ||
        !requested.contains(id) ||
        seen.contains(id) ||
        snippet is! Map<String, dynamic> ||
        status is! Map<String, dynamic> ||
        status['privacyStatus'] != 'public' ||
        status['embeddable'] != true) {
      continue;
    }
    if (content is Map<String, dynamic>) {
      final restriction = content['regionRestriction'];
      if (restriction is Map<String, dynamic>) {
        final blocked = restriction['blocked'];
        final allowed = restriction['allowed'];
        if (blocked is List && blocked.contains('PH')) continue;
        if (allowed is List && !allowed.contains('PH')) continue;
      }
    }
    final title = snippet['title'];
    final channel = snippet['channelTitle'];
    final description = snippet['description'];
    if (title is! String ||
        title.trim().isEmpty ||
        channel is! String ||
        channel.trim().isEmpty) {
      continue;
    }
    if (!isPotentialKaraokeMetadata(
      title,
      description is String ? description : '',
    )) {
      continue;
    }
    String? thumbnail;
    final thumbs = snippet['thumbnails'];
    if (thumbs is Map<String, dynamic>) {
      for (final size in ['high', 'medium', 'default']) {
        final value = thumbs[size];
        if (value is Map<String, dynamic> && value['url'] is String) {
          final url = value['url'] as String;
          if (Uri.tryParse(url)?.scheme == 'https') {
            thumbnail = url;
            break;
          }
        }
      }
    }
    seen.add(id);
    candidates.add(
      DiscoveryCandidate(
        videoId: id,
        originalTitle: title,
        description: description is String ? description : '',
        channelTitle: channel,
        thumbnailUrl: thumbnail,
        discoveredAt: checkedAt,
      ),
    );
  }
  return candidates;
}

bool isPotentialKaraokeMetadata(String title, String description) {
  if (RegExp(
    r'\b(official music video|official audio|live performance|live concert|reaction video|reaction|music video|full album|tutorial|vocal cover|singing cover|cover song)\b',
    caseSensitive: false,
  ).hasMatch(title)) {
    return false;
  }
  // A description may promote other karaoke uploads while the video itself
  // is ordinary music. Require the actual result title to describe karaoke.
  return RegExp(
    r'\b(karaoke|videoke|minus[ -]?one|instrumental|sing[ -]?along|backing track)\b',
    caseSensitive: false,
  ).hasMatch(title);
}
