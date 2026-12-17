import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/queue_wait_estimate.dart';
import 'package:koke_mobile/songbook/youtube_result.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';

YouTubeResult _hit(String id, String title) => YouTubeResult(
  videoId: id,
  title: title,
  description: '',
  channelTitle: 'Fixture Channel',
);

Map<String, dynamic> _item(
  String id,
  String title, {
  bool embeddable = true,
  String privacy = 'public',
  bool blocked = false,
  String? duration,
}) => {
  'id': id,
  'snippet': {
    'title': title,
    'description': 'Fixture description',
    'channelTitle': 'Fixture Karaoke Channel',
    'thumbnails': {
      'default': {'url': 'https://example.test/$id.jpg'},
    },
  },
  'status': {'privacyStatus': privacy, 'embeddable': embeddable},
  'contentDetails': {
    'duration': ?duration,
    if (blocked)
      'regionRestriction': {
        'blocked': ['PH'],
      },
  },
};

class _Search extends YouTubeSearchApi {
  _Search(this.hits) : super(apiKey: 'fixture-only');
  final List<YouTubeResult> hits;
  final queries = <String>[];

  @override
  Future<List<YouTubeResult>> search(String query) async {
    queries.add(query);
    return hits;
  }
}

void main() {
  test('strict screen requires requested song and explicit karaoke title', () {
    expect(
      isStrictKaraokeMatch('Bed of Roses Karaoke', '', 'Bed of Roses'),
      isTrue,
    );
    expect(isStrictKaraokeMatch('Zombie Karaoke', '', 'Zombie'), isTrue);
    expect(
      isStrictKaraokeMatch('Totoy Bibo Karaoke', '', 'Totoy Bibo'),
      isTrue,
    );
    expect(
      isStrictKaraokeMatch(
        'Bed of Roses Official Music Video Karaoke',
        '',
        'Bed of Roses',
      ),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch(
        'Bed of Roses Official Audio Karaoke',
        '',
        'Bed of Roses',
      ),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch('Bed of Roses Live Karaoke', '', 'Bed of Roses'),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch(
        'Bed of Roses Vocal Cover Karaoke',
        '',
        'Bed of Roses',
      ),
      isFalse,
    );
    expect(isStrictKaraokeMatch('Zombie Karaoke', '', 'Bed of Roses'), isFalse);
    expect(
      isStrictKaraokeMatch('Bed of Roses Instrumental', '', 'Bed of Roses'),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch('Bed of Roses', 'Karaoke channel', 'Bed of Roses'),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch('Zombie Sing Along Karaoke', '', 'Zombie'),
      isTrue,
    );
    expect(isStrictKaraokeMatch('Zombie Minus One', '', 'Zombie'), isTrue);
    expect(
      isStrictKaraokeMatch('Perfect Karaoke Lyrics Video', '', 'Perfect'),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch(
        'Narda Karaoke',
        '',
        'Narda',
        channelTitle: 'Music Reaction Channel',
      ),
      isFalse,
    );
    expect(
      isStrictKaraokeMatch(
        'Narda Karaoke',
        '',
        'Narda',
        channelTitle: 'Karaoke Studio',
      ),
      isTrue,
    );
    expect(
      isStrictKaraokeMatch('Zombie Karaoke', 'No karaoke here', 'Zombie'),
      isFalse,
    );
  });

  test('details reject private, nonembeddable and PH-blocked IDs', () {
    final body = jsonEncode({
      'items': [
        _item('abcdefghijk', 'Zombie Karaoke'),
        _item('mnopqrstuvw', 'Zombie Karaoke', embeddable: false),
        _item('zyxwvutsrqp', 'Zombie Karaoke', privacy: 'private'),
        _item('12345678901', 'Zombie Karaoke', blocked: true),
        _item('abcdefghijk', 'Zombie Karaoke'),
      ],
    });
    final parsed = parseLiveVideoDetails(body, [
      'abcdefghijk',
      'mnopqrstuvw',
      'zyxwvutsrqp',
      '12345678901',
    ]);
    expect(parsed.keys, ['abcdefghijk']);
    expect(
      parsed['abcdefghijk']?.thumbnailUrl,
      'https://example.test/abcdefghijk.jpg',
    );
  });

  test(
    'ordinary title expands; duplicate IDs get one details lookup and recheck',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      var detailCalls = 0;
      String? packageHeader;
      String? certHeader;
      server.listen((request) async {
        detailCalls++;
        packageHeader = request.headers.value('X-Android-Package');
        certHeader = request.headers.value('X-Android-Cert');
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [
              _item('abcdefghijk', 'Zombie Karaoke', duration: 'PT4M'),
            ],
          }),
        );
        await request.response.close();
      });
      final search = _Search([_hit('abcdefghijk', 'Zombie Karaoke')]);
      var durationCalls = 0;
      final durationCache = QueueDurationCache(lookup: (_) async {
        durationCalls++;
        return const {};
      });
      final live = LiveKaraokeSearch(
        searchApi: search,
        durationCache: durationCache,
        androidIdentity: () async => const AndroidApiIdentity(
          'com.koke.mobile',
          '00112233445566778899AABBCCDDEEFF00112233',
        ),
        detailsEndpoint: Uri.parse(
          'http://127.0.0.1:${server.port}/youtube/v3/videos',
        ),
      );
      final found = await live.search('Zombie');
      expect(search.queries, ['Zombie Karaoke', 'Zombie Instrumental Karaoke']);
      expect(found.map((item) => item.videoId), ['abcdefghijk']);
      expect(found.single.durationMs, 240000);
      expect(durationCache.metadataFor('abcdefghijk')!.fetchedAt,
          found.single.checkedAt);
      expect(await durationCache.lookup(['abcdefghijk']),
          {'abcdefghijk': 240000});
      expect(durationCalls, 0);
      expect(detailCalls, 1);
      expect(packageHeader, 'com.koke.mobile');
      expect(certHeader, '00112233445566778899AABBCCDDEEFF00112233');
      expect((await live.revalidate(found.single))?.videoId, 'abcdefghijk');
      expect(detailCalls, 2);
    },
  );

  test(
    'empty search tries fallback variants; qualified query is sent once',
    () async {
      final search = _Search(const []);
      final live = LiveKaraokeSearch(searchApi: search);
      expect(await live.search('Bed of Roses'), isEmpty);
      expect(search.queries, [
        'Bed of Roses Karaoke',
        'Bed of Roses Instrumental Karaoke',
        'Bed of Roses Minus One',
        'Bed of Roses Sing Along',
      ]);
      search.queries.clear();
      expect(await live.search('Zombie Karaoke'), isEmpty);
      expect(search.queries, ['Zombie Karaoke']);
    },
  );
}
