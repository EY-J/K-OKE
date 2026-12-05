import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'youtube_result.dart';

enum YouTubeSearchFailure {
  missingKey,
  androidIdentity,
  invalidKey,
  quotaExceeded,
  network,
  timeout,
  invalidResponse,
  http,
}

class YouTubeSearchException implements Exception {
  const YouTubeSearchException(this.kind, this.message);
  final YouTubeSearchFailure kind;
  final String message;

  @override
  String toString() => message;
}

class AndroidApiIdentity {
  const AndroidApiIdentity(this.packageName, this.certificateSha1);
  final String packageName;
  final String certificateSha1;
}

typedef AndroidIdentityProvider = Future<AndroidApiIdentity> Function();

Future<AndroidApiIdentity> installedAndroidIdentity() async {
  if (!Platform.isAndroid) {
    throw const YouTubeSearchException(
      YouTubeSearchFailure.androidIdentity,
      'YouTube search currently requires an Android app-restricted key.',
    );
  }
  try {
    const channel = MethodChannel('com.koke.mobile/api_identity');
    final result = await channel.invokeMapMethod<String, dynamic>(
      'getIdentity',
    );
    final packageName = result?['packageName'];
    final certificate = result?['certificateSha1'];
    if (packageName is! String ||
        packageName.isEmpty ||
        certificate is! String ||
        !RegExp(r'^[A-Fa-f0-9]{40}$').hasMatch(certificate)) {
      throw const FormatException('Missing signing identity');
    }
    return AndroidApiIdentity(packageName, certificate);
  } catch (_) {
    throw const YouTubeSearchException(
      YouTubeSearchFailure.androidIdentity,
      'Could not read this Android app signing identity.',
    );
  }
}

class YouTubeSearchApi {
  YouTubeSearchApi({
    this.apiKey = const String.fromEnvironment('YOUTUBE_API_KEY'),
    AndroidIdentityProvider? androidIdentity,
    Uri? endpoint,
    HttpClient Function()? clientFactory,
  }) : _androidIdentity = androidIdentity ?? installedAndroidIdentity,
       _endpoint =
           endpoint ?? Uri.https('www.googleapis.com', '/youtube/v3/search'),
       _clientFactory = clientFactory ?? HttpClient.new;

  final String apiKey;
  final AndroidIdentityProvider _androidIdentity;
  final Uri _endpoint;
  final HttpClient Function() _clientFactory;

  Future<List<YouTubeResult>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    if (apiKey.trim().isEmpty) {
      throw const YouTubeSearchException(
        YouTubeSearchFailure.missingKey,
        'YouTube search is not configured. Add YOUTUBE_API_KEY when building the app.',
      );
    }
    final identity = await _androidIdentity();
    final uri = _endpoint.replace(
      queryParameters: {
        'part': 'snippet',
        'type': 'video',
        'videoEmbeddable': 'true',
        'maxResults': '10',
        'regionCode': 'PH',
        'safeSearch': 'moderate',
        'order': 'relevance',
        'q': q,
        'key': apiKey,
      },
    );
    for (var attempt = 0; attempt < 2; attempt++) {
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
        if (response.statusCode >= 500 && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          continue;
        }
        if (response.statusCode != 200) {
          if (kDebugMode) {
            debugPrint(formatYouTubeApiDiagnostic(
              response.statusCode, body, secret: apiKey,
            ));
          }
          throw classifyYouTubeApiError(response.statusCode, body);
        }
        return parseYouTubeSearchResponse(body);
      } on YouTubeSearchException {
        rethrow;
      } on TimeoutException {
        if (attempt == 1) {
          throw const YouTubeSearchException(
            YouTubeSearchFailure.timeout,
            'YouTube search timed out. Check the network and try again.',
          );
        }
      } on SocketException {
        if (attempt == 1) {
          throw const YouTubeSearchException(
            YouTubeSearchFailure.network,
            'Network unavailable. Check Wi-Fi and try again.',
          );
        }
      } on HttpException {
        if (attempt == 1) {
          throw const YouTubeSearchException(
            YouTubeSearchFailure.network,
            'Could not reach YouTube. Check the network and try again.',
          );
        }
      } on IOException {
        if (attempt == 1) {
          throw const YouTubeSearchException(
            YouTubeSearchFailure.network,
            'Could not reach YouTube. Check the network and try again.',
          );
        }
      } finally {
        client.close(force: true);
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    throw const YouTubeSearchException(
      YouTubeSearchFailure.network,
      'Could not reach YouTube. Try again.',
    );
  }
}

/// Bounded, debug-only diagnostic data. Never include a request URL or headers.
String formatYouTubeApiDiagnostic(int httpStatus, String body, {String secret = ''}) {
  String clean(Object? value) {
    if (value == null) return '-';
    var text = value.toString();
    if (secret.isNotEmpty) text = text.replaceAll(secret, '[REDACTED]');
    text = text.replaceAll(RegExp(r'AIza[\w-]+'), '[REDACTED]');
    text = text.replaceAll(RegExp(r'https?://\S+'), '[URL]');
    text = text.replaceAll(RegExp(r'(key|token|credential|secret)\s*[:=]\s*[^\s,;]+', caseSensitive: false), '[REDACTED]');
    text = text.replaceAll(RegExp(r'[\r\n\t]'), ' ');
    return text.length <= 240 ? text : '${text.substring(0, 240)}…';
  }

  final fields = <String>['http=$httpStatus'];
  try {
    final data = jsonDecode(body);
    if (data is Map && data['error'] is Map) {
      final error = data['error'] as Map;
      for (final key in ['code', 'message', 'status']) {
        fields.add('error.$key=${clean(error[key])}');
      }
      final details = error['errors'];
      if (details is List) {
        for (var i = 0; i < details.length && i < 3; i++) {
          final item = details[i];
          if (item is! Map) continue;
          for (final key in ['reason', 'domain', 'message']) {
            fields.add('errors[$i].$key=${clean(item[key])}');
          }
        }
      }
    } else {
      fields.add('error=unstructured');
    }
  } catch (_) {
    fields.add('error=malformed');
  }
  return 'YouTube API diagnostic: ${fields.join(' | ')}';
}

List<YouTubeResult> parseYouTubeSearchResponse(String body) {
  try {
    final data = jsonDecode(body);
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      throw const FormatException('Missing search items');
    }
    return [
      for (final item in data['items'] as List)
        ?YouTubeResult.fromSearchItem(item),
    ];
  } catch (_) {
    throw const YouTubeSearchException(
      YouTubeSearchFailure.invalidResponse,
      'YouTube returned an invalid search response.',
    );
  }
}

YouTubeSearchException classifyYouTubeApiError(int status, String body) {
  String? reason;
  try {
    final data = jsonDecode(body);
    if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
      final error = data['error'] as Map<String, dynamic>;
      final errors = error['errors'];
      if (errors is List &&
          errors.isNotEmpty &&
          errors.first is Map<String, dynamic>) {
        reason = (errors.first as Map<String, dynamic>)['reason'] as String?;
      }
      reason ??= error['status'] as String?;
    }
  } catch (_) {
    // A non-JSON HTTP error still receives a safe status message.
  }
  if (status == 429 ||
      const {
        'quotaExceeded',
        'dailyLimitExceeded',
        'rateLimitExceeded',
        'RESOURCE_EXHAUSTED',
      }.contains(reason)) {
    return const YouTubeSearchException(
      YouTubeSearchFailure.quotaExceeded,
      'YouTube search quota or rate limit reached. Try again later.',
    );
  }
  if (const {
        'keyInvalid',
        'keyExpired',
        'API_KEY_INVALID',
        'accessNotConfigured',
        'API_KEY_ANDROID_APP_BLOCKED',
        'API_KEY_SERVICE_BLOCKED',
        'PERMISSION_DENIED',
      }.contains(reason) ||
      status == 401) {
    return const YouTubeSearchException(
      YouTubeSearchFailure.invalidKey,
      'YouTube API key is invalid or its access is not configured.',
    );
  }
  if (status == 403) {
    return const YouTubeSearchException(
      YouTubeSearchFailure.invalidKey,
      'YouTube API access denied. Check API and Android app key restrictions.',
    );
  }
  return YouTubeSearchException(
    YouTubeSearchFailure.http,
    'YouTube search failed (HTTP $status). Try again.',
  );
}
