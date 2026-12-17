import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:koke_mobile/songbook/youtube_api_usage.dart';

const _identity = AndroidApiIdentity(
  'com.koke.mobile',
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
);

Map<String, dynamic> _item({
  String? videoId = 'M7lc1UVf-VE',
  Map<String, dynamic>? thumbnails,
}) => {
  'id': {'kind': 'youtube#video', 'videoId': videoId},
  'snippet': {
    'title': 'Original Karaoke Title',
    'description': 'Original description',
    'channelTitle': 'Original Channel',
    'thumbnails':
        thumbnails ??
        {
          'medium': {'url': 'https://example.test/medium.jpg'},
          'high': {'url': 'https://example.test/high.jpg'},
        },
  },
};

void main() {
  setUp(() => YouTubeApiUsage.instance.resetForTest());
  test('parses original fields and prefers high thumbnail', () {
    final results = parseYouTubeSearchResponse(
      jsonEncode({
        'items': [_item()],
      }),
    );
    expect(results, hasLength(1));
    expect(results.single.videoId, 'M7lc1UVf-VE');
    expect(results.single.title, 'Original Karaoke Title');
    expect(results.single.description, 'Original description');
    expect(results.single.channelTitle, 'Original Channel');
    expect(results.single.thumbnailUrl, 'https://example.test/high.jpg');
  });

  test(
    'skips missing or invalid video IDs and tolerates missing thumbnails',
    () {
      final results = parseYouTubeSearchResponse(
        jsonEncode({
          'items': [
            _item(videoId: null),
            _item(videoId: 'bad'),
            _item(thumbnails: {}),
          ],
        }),
      );
      expect(results, hasLength(1));
      expect(results.single.thumbnailUrl, isNull);
    },
  );

  test('empty results and invalid response are distinct', () {
    expect(parseYouTubeSearchResponse('{"items":[]}'), isEmpty);
    expect(
      () => parseYouTubeSearchResponse('{"unexpected":1}'),
      throwsA(
        isA<YouTubeSearchException>().having(
          (e) => e.kind,
          'kind',
          YouTubeSearchFailure.invalidResponse,
        ),
      ),
    );
  });

  test('missing key is reported before an API request', () async {
    final api = YouTubeSearchApi(
      apiKey: '',
      androidIdentity: () async => _identity,
    );
    expect(
      () => api.search('karaoke'),
      throwsA(
        isA<YouTubeSearchException>().having(
          (e) => e.kind,
          'kind',
          YouTubeSearchFailure.missingKey,
        ),
      ),
    );
  });

  test(
    'sends documented search parameters and Android identity headers',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requestSeen = server.first.then((request) async {
        expect(request.uri.path, '/youtube/v3/search');
        expect(request.uri.queryParameters, containsPair('part', 'snippet'));
        expect(request.uri.queryParameters, containsPair('type', 'video'));
        expect(
          request.uri.queryParameters,
          containsPair('videoEmbeddable', 'true'),
        );
        expect(request.uri.queryParameters, containsPair('maxResults', '10'));
        expect(request.uri.queryParameters, containsPair('regionCode', 'PH'));
        expect(
          request.uri.queryParameters,
          containsPair('safeSearch', 'moderate'),
        );
        expect(request.uri.queryParameters, containsPair('order', 'relevance'));
        expect(request.uri.queryParameters, containsPair('q', 'OPM karaoke'));
        expect(request.uri.queryParameters, containsPair('key', 'test-key'));
        expect(request.headers.value('X-Android-Package'), 'com.koke.mobile');
        expect(
          request.headers.value('X-Android-Cert'),
          _identity.certificateSha1,
        );
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [_item()],
          }),
        );
        await request.response.close();
      });
      final api = YouTubeSearchApi(
        apiKey: 'test-key',
        androidIdentity: () async => _identity,
        endpoint: Uri.parse(
          'http://127.0.0.1:${server.port}/youtube/v3/search',
        ),
      );
      expect(await api.search('  OPM karaoke  '), hasLength(1));
      await requestSeen;
    },
  );

  test(
    'classifies invalid key, quota and other HTTP errors without leaking key',
    () async {
      for (final (status, reason, expected) in [
        (400, 'keyInvalid', YouTubeSearchFailure.invalidKey),
        (400, 'badRequest', YouTubeSearchFailure.http),
        (400, 'invalidSearchFilter', YouTubeSearchFailure.http),
        (
          400,
          'API_KEY_ANDROID_APP_BLOCKED',
          YouTubeSearchFailure.androidAppBlocked,
        ),
        (
          403,
          'API_KEY_ANDROID_APP_BLOCKED',
          YouTubeSearchFailure.androidAppBlocked,
        ),
        (403, 'API_KEY_SERVICE_BLOCKED', YouTubeSearchFailure.apiRestricted),
        (403, 'accessNotConfigured', YouTubeSearchFailure.apiNotEnabled),
        (403, 'quotaExceeded', YouTubeSearchFailure.dailyQuotaExceeded),
        (429, 'rateLimitExceeded', YouTubeSearchFailure.rateLimited),
        (418, 'other', YouTubeSearchFailure.http),
      ]) {
        YouTubeApiUsage.instance.resetForTest();
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final served = server.first.then((request) async {
          request.response.statusCode = status;
          request.response.write(
            jsonEncode({
              'error': {
                'errors': [
                  {'reason': reason},
                ],
              },
            }),
          );
          await request.response.close();
        });
        final api = YouTubeSearchApi(
          apiKey: 'private-test-key',
          androidIdentity: () async => _identity,
          endpoint: Uri.parse(
            'http://127.0.0.1:${server.port}/youtube/v3/search',
          ),
        );
        try {
          await api.search('karaoke');
          fail('Expected HTTP failure');
        } on YouTubeSearchException catch (error) {
          expect(error.kind, expected);
          expect(error.message, isNot(contains('private-test-key')));
        } finally {
          await served;
          await server.close(force: true);
        }
      }
    },
  );

  test(
    'structured diagnostics contain reasons but redact credentials and URLs',
    () {
      final diagnostic = formatYouTubeApiDiagnostic(
        400,
        jsonEncode({
          'error': {
            'code': 400,
            'message': 'Bad request for key=private-test-key https://example.test/?key=private-test-key',
            'status': 'INVALID_ARGUMENT',
            'errors': [
              {
                'reason': 'invalidSearchFilter',
                'domain': 'youtube.search',
                'message': 'API key private-test-key was rejected',
              },
            ],
          },
        }),
        secret: 'private-test-key',
      );
      expect(diagnostic, contains('http=400'));
      expect(diagnostic, contains('error.code=400'));
      expect(diagnostic, contains('error.status=INVALID_ARGUMENT'));
      expect(diagnostic, contains('errors[0].reason=invalidSearchFilter'));
      expect(diagnostic, contains('errors[0].domain=youtube.search'));
      expect(diagnostic, isNot(contains('private-test-key')));
      expect(diagnostic, isNot(contains('https://')));
      expect(
        formatYouTubeApiDiagnostic(400, '<html>bad</html>'),
        contains('error=malformed'),
      );
    },
  );

  test('structured Google ErrorInfo identifies a release access denial', () {
    final body = jsonEncode({
      'error': {
        'code': 403,
        'status': 'PERMISSION_DENIED',
        'message': 'Permission denied on the service.',
        'errors': [
          {'reason': 'forbidden', 'domain': 'global'},
        ],
        'details': [
          {
            '@type': 'type.googleapis.com/google.rpc.ErrorInfo',
            'reason': 'ACCESS_DENIED',
            'domain': 'youtube.googleapis.com',
          },
        ],
      },
    });
    final failure = classifyYouTubeApiError(403, body);
    expect(failure.kind, YouTubeSearchFailure.accessDenied);
    expect(failure.message, isNot(contains('API key')));
    expect(
      formatYouTubeApiDiagnostic(403, body),
      contains('details[0].reason=ACCESS_DENIED'),
    );
  });

  test('structured API policy failures remain distinct and safe', () {
    for (final (reason, expected) in [
      ('API_KEY_ANDROID_APP_BLOCKED', YouTubeSearchFailure.androidAppBlocked),
      ('API_KEY_SERVICE_BLOCKED', YouTubeSearchFailure.apiRestricted),
      ('SERVICE_DISABLED', YouTubeSearchFailure.apiNotEnabled),
      ('RESOURCE_EXHAUSTED', YouTubeSearchFailure.quotaExceeded),
    ]) {
      final body = jsonEncode({
        'error': {
          'status': 'PERMISSION_DENIED',
          'details': [
            {'reason': reason},
          ],
        },
      });
      expect(classifyYouTubeApiError(403, body).kind, expected);
    }
    expect(
      classifyYouTubeApiError(403, '<html>error</html>').kind,
      YouTubeSearchFailure.accessDenied,
    );
  });

  test(
    'unreachable API reports network failure without exposing key',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close(force: true);
      final api = YouTubeSearchApi(
        apiKey: 'private-test-key',
        androidIdentity: () async => _identity,
        endpoint: Uri.parse('http://127.0.0.1:$port/youtube/v3/search'),
      );
      try {
        await api.search('Zombie');
        fail('Expected network failure');
      } on YouTubeSearchException catch (error) {
        expect(error.kind, YouTubeSearchFailure.network);
        expect(error.message, isNot(contains('private-test-key')));
      }
    },
  );
}
