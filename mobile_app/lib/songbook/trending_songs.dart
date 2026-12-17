import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'songbook_repository.dart';
import 'youtube_search_api.dart';
import 'youtube_api_usage.dart';

const trendingCacheLifetime = Duration(hours: 24);
const trendingMaximumRetention = Duration(days: 30);
const _retryInterval = Duration(minutes: 15);
const _videoIdPattern = r'^[A-Za-z0-9_-]{11}$';

class TrendingSong {
  const TrendingSong(this.videoId, this.title, this.artist);

  final String videoId;
  final String title;
  final String artist;

  Map<String, String> toJson() => {
    'video_id': videoId,
    'title': title,
    'artist': artist,
  };

  static TrendingSong? fromJson(Map<String, dynamic> value) {
    final id = value['video_id'];
    final title = value['title'];
    final artist = value['artist'];
    if (id is! String ||
        !RegExp(_videoIdPattern).hasMatch(id) ||
        title is! String ||
        title.trim().isEmpty ||
        artist is! String ||
        artist.trim().isEmpty) {
      return null;
    }
    return TrendingSong(id, title, artist);
  }
}

String _plain(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .trim();

String _identity(String value) =>
    normalizeSongbookText(value).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Accept only music-chart videos with a defensible song/artist identity.
/// This never authorizes the source video for karaoke playback.
List<TrendingSong> eligibleTrendingSongs(Map<String, dynamic> response) {
  final raw = response['items'];
  if (raw is! List) {
    throw const FormatException('Invalid YouTube chart response');
  }
  final excluded = RegExp(
    r'\b(reaction|review|cover|mashup|compilation|playlist|trailer|teaser|'
    r'karaoke|lyric(?:s)?|live|performance|dance practice|shorts|remaster)\b',
    caseSensitive: false,
  );
  final suffix = RegExp(
    r'\s*(?:\((?:official )?(?:music )?(?:video|audio)\)|'
    r'\[(?:official )?(?:music )?(?:video|audio)\]|'
    r'\|\s*(?:official )?(?:music )?(?:video|audio))\s*$',
    caseSensitive: false,
  );
  final seen = <String>{};
  final songs = <TrendingSong>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final id = item['id'];
    final snippet = item['snippet'];
    if (id is! String ||
        !RegExp(_videoIdPattern).hasMatch(id) ||
        snippet is! Map ||
        snippet['categoryId'] != '10' ||
        (snippet['liveBroadcastContent'] != null &&
            snippet['liveBroadcastContent'] != 'none')) {
      continue;
    }
    final rawTitle = snippet['title'];
    final rawChannel = snippet['channelTitle'];
    if (rawTitle is! String ||
        rawChannel is! String ||
        excluded.hasMatch(rawTitle)) {
      continue;
    }
    final fullTitle = _plain(rawTitle);
    final channel = _plain(rawChannel);
    String artist;
    String title;
    final parts = fullTitle.split(RegExp(r'\s[-–—]\s'));
    if (parts.length == 2) {
      artist = parts.first.trim();
      title = parts.last.replaceFirst(suffix, '').trim();
    } else if (channel.toLowerCase().endsWith(' - topic') &&
        parts.length == 1) {
      artist = channel.substring(0, channel.length - ' - Topic'.length).trim();
      title = fullTitle.replaceFirst(suffix, '').trim();
    } else {
      continue;
    }
    if (title.isEmpty ||
        artist.isEmpty ||
        title.length > 120 ||
        artist.length > 80 ||
        excluded.hasMatch(title) ||
        excluded.hasMatch(artist)) {
      continue;
    }
    final primaryArtist = artist
        .split(
          RegExp(r'\s(?:feat\.?|ft\.?|x)\s|\s[&,]\s', caseSensitive: false),
        )
        .first;
    final channelIdentity = _identity(channel)
        .replaceFirst(RegExp(r'(?:official|vevo|topic)+$'), '');
    final artistIdentity = _identity(primaryArtist);
    if (artistIdentity.length < 2 ||
        channelIdentity.isEmpty ||
        !channelIdentity.contains(artistIdentity)) {
      continue;
    }
    final key = '${_identity(title)}|${_identity(artist)}';
    if (seen.add(key)) songs.add(TrendingSong(id, title, artist));
  }
  return List.unmodifiable(songs);
}

List<TrendingSong> selectTrendingSongs(
  List<TrendingSong> pool,
  Set<String> previousIds,
  Random random, {
  Set<String> avoidSongKeys = const {},
}) {
  final remaining = pool.toList();
  final selected = <TrendingSong>[];
  while (selected.length < 5 && remaining.isNotEmpty) {
    final novel = remaining
        .where(
          (song) =>
              !previousIds.contains(song.videoId) &&
              !avoidSongKeys.contains(trendingSongKey(song)),
        )
        .toList();
    final fresh = remaining
        .where((song) => !previousIds.contains(song.videoId))
        .toList();
    final candidates = novel.isNotEmpty
        ? novel
        : fresh.isNotEmpty
        ? fresh
        : remaining;
    final song = candidates[random.nextInt(candidates.length)];
    selected.add(song);
    remaining.remove(song);
  }
  return List.unmodifiable(selected);
}

String trendingSongKey(TrendingSong song) =>
    '${normalizeSongbookText(song.title)}|${normalizeSongbookText(song.artist)}';

class TrendingSnapshot {
  const TrendingSnapshot(
    this.songs,
    this.updatedAt, {
    this.unavailable = false,
  });
  final List<TrendingSong> songs;
  final DateTime? updatedAt;
  final bool unavailable;
}

abstract class TrendingSongsAccess {
  Future<TrendingSnapshot> load();
  Future<void> close();
}

class TrendingSongsStore {
  TrendingSongsStore._(this.db);
  final Database db;

  static Future<TrendingSongsStore> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath =
        path ??
        '${await selectedFactory.getDatabasesPath()}${Platform.pathSeparator}koke_trending_songs.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async => db.execute('PRAGMA secure_delete = ON'),
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE trending_pool ('
            'id INTEGER PRIMARY KEY CHECK (id = 1), '
            'updated_ms INTEGER NOT NULL, pool_json TEXT NOT NULL)',
          );
        },
      ),
    );
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.delete('trending_pool',
      where: 'updated_ms <= ? OR updated_ms > ?',
      whereArgs: [nowMs - trendingMaximumRetention.inMilliseconds, nowMs]);
    return TrendingSongsStore._(db);
  }

  Future<TrendingSnapshot?> read(DateTime now) async {
    final rows = await db.query('trending_pool', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return null;
    final updatedAt = DateTime.fromMillisecondsSinceEpoch(
      rows.single['updated_ms'] as int,
    );
    if (updatedAt.isAfter(now) ||
        now.difference(updatedAt) >= trendingMaximumRetention) {
      await db.delete('trending_pool', where: 'id = 1');
      return null;
    }
    try {
      final raw = jsonDecode(rows.single['pool_json'] as String) as List;
      final songs = raw
          .whereType<Map>()
          .map((item) => TrendingSong.fromJson(Map<String, dynamic>.from(item)))
          .whereType<TrendingSong>()
          .toList(growable: false);
      return TrendingSnapshot(songs, updatedAt);
    } catch (_) {
      await db.delete('trending_pool', where: 'id = 1');
      return null;
    }
  }

  Future<void> write(TrendingSnapshot snapshot) async {
    await db.insert('trending_pool', {
      'id': 1,
      'updated_ms': snapshot.updatedAt!.millisecondsSinceEpoch,
      'pool_json': jsonEncode(
        snapshot.songs.map((song) => song.toJson()).toList(),
      ),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> close() => db.close();
}

typedef TrendingFetch = Future<Map<String, dynamic>> Function(
  Uri uri,
  AndroidApiIdentity identity,
);

/// Shared, Android-identified metadata transport. Never logs URLs or keys.
Future<Map<String, dynamic>> fetchYouTubeMetadata(
  Uri uri,
  AndroidApiIdentity identity,
  {YouTubeRequestSource source = YouTubeRequestSource.trending,}
) async {
  final kind = uri.path.endsWith('/search')
      ? YouTubeRequestKind.search : YouTubeRequestKind.videos;
  if (YouTubeApiUsage.instance.isBlocked(kind)) {
    throw const YouTubeSearchException(
      YouTubeSearchFailure.quotaExceeded,
      'YouTube metadata is temporarily unavailable.',
    );
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    YouTubeApiUsage.instance.recordRequest(kind, source);
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 8));
    request.headers.set('X-Android-Package', identity.packageName);
    request.headers.set('X-Android-Cert', identity.certificateSha1);
    final response = await request.close().timeout(const Duration(seconds: 8));
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 8))) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) {
        throw const FormatException('YouTube response too large');
      }
    }
    final body = utf8.decode(bytes);
    if (response.statusCode != HttpStatus.ok) {
      final error = classifyYouTubeApiError(response.statusCode, body);
      observeYouTubeApiFailure(kind, error);
      throw error;
    }
    return jsonDecode(body) as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

class TrendingSongsRepository implements TrendingSongsAccess {
  TrendingSongsRepository(
    this.store, {
    required this.apiKey,
    AndroidIdentityProvider? androidIdentity,
    TrendingFetch? fetch,
    DateTime Function()? clock,
  }) : _androidIdentity = androidIdentity ?? installedAndroidIdentity,
       _fetch = fetch ?? fetchYouTubeMetadata,
       _clock = clock ?? DateTime.now;

  final TrendingSongsStore store;
  final String apiKey;
  final AndroidIdentityProvider _androidIdentity;
  final TrendingFetch _fetch;
  final DateTime Function() _clock;
  Future<TrendingSnapshot>? _pending;
  DateTime? _lastAttempt;

  static Future<TrendingSongsRepository> open() async =>
      TrendingSongsRepository(
        await TrendingSongsStore.open(),
        apiKey: const String.fromEnvironment('YOUTUBE_API_KEY'),
      );

  @override
  Future<TrendingSnapshot> load() {
    if (_pending != null) {
      YouTubeApiUsage.instance.recordDeduplicated(YouTubeRequestSource.trending);
      return _pending!;
    }
    return _pending = _load().whenComplete(() => _pending = null);
  }

  Future<TrendingSnapshot> _load() async {
    final now = _clock();
    final cached = await store.read(now);
    if (cached != null &&
        now.difference(cached.updatedAt!) < trendingCacheLifetime) {
      YouTubeApiUsage.instance.recordCacheHit(YouTubeRequestSource.trending);
      return cached;
    }
    YouTubeApiUsage.instance.recordCacheMiss(YouTubeRequestSource.trending);
    final fallback = TrendingSnapshot(
      cached?.songs ?? const [],
      cached?.updatedAt,
      unavailable: true,
    );
    if (apiKey.trim().isEmpty ||
        YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos) ||
        (_lastAttempt != null &&
            now.difference(_lastAttempt!) < _retryInterval)) {
      return fallback;
    }
    _lastAttempt = now;
    try {
      final identity = await _androidIdentity();
      final uri = Uri.https('www.googleapis.com', '/youtube/v3/videos', {
        'chart': 'mostPopular',
        'regionCode': 'PH',
        'videoCategoryId': '10',
        'part': 'snippet',
        'maxResults': '50',
        'key': apiKey,
      });
      final songs = eligibleTrendingSongs(await _fetch(uri, identity));
      final snapshot = TrendingSnapshot(songs, now);
      await store.write(snapshot);
      return snapshot;
    } catch (_) {
      return fallback;
    }
  }

  @override
  Future<void> close() => store.close();
}
