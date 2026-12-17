import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';

class _ForgetPlatform extends SharedSessionPlatform {
  bool deleted = false;

  @override
  Future<void> delete() async {
    deleted = true;
  }
}

class _PairingPlatform extends SharedSessionPlatform {
  SharedCredential? saved;
  bool unreadable = false;
  bool failDelete = false;
  int writes = 0;
  Completer<SharedCredential?>? delayedRead;
  Completer<void>? delayedDelete;

  @override
  Future<SharedCredential?> read() async {
    if (delayedRead case final pending?) return pending.future;
    if (unreadable) throw const FormatException('Unreadable');
    return saved;
  }

  @override
  Future<void> write(SharedCredential value) async {
    writes++;
    saved = value;
  }

  @override
  Future<void> delete() async {
    if (delayedDelete case final pending?) await pending.future;
    if (failDelete) throw StateError('Storage unavailable');
    saved = null;
    unreadable = false;
  }

  @override
  Future<List<SharedTvEndpoint>> discover() async => const [];
}

void main() {
  test(
    'TV played-song metadata requires a valid playback and video identity',
    () {
      final entry = {
        'playback_id': 'instance-1',
        'video_id': 'ki6GPleDNPg',
        'title': 'Song',
        'artist': '',
        'channel': 'Karaoke',
        'played_at_ms': 1234,
        'duration_ms': 0,
      };
      expect(SharedPlayedSong.parse(entry).playbackId, 'instance-1');
      expect(
        () => SharedPlayedSong.parse({...entry, 'video_id': 'bad'}),
        throwsFormatException,
      );
      expect(
        () => SharedPlayedSong.parse({...entry, 'played_at_ms': -1}),
        throwsFormatException,
      );
    },
  );
  test('saved-session reconnect backoff stays bounded after long outages', () {
    final delays = List.generate(
      12,
      (attempt) => v2ReconnectDelay(attempt, jitterMilliseconds: 500),
    );
    expect(delays.take(6).toList(), [
      const Duration(milliseconds: 2500),
      const Duration(milliseconds: 4500),
      const Duration(milliseconds: 8500),
      const Duration(milliseconds: 16500),
      const Duration(milliseconds: 30500),
      const Duration(milliseconds: 30500),
    ]);
    expect(delays.skip(6), everyElement(const Duration(milliseconds: 30500)));
    expect(
      v2ReconnectDelay(1000, jitterMilliseconds: 9999),
      const Duration(milliseconds: 30999),
    );
  });

  test('saved pairing can be removed locally while disconnected', () async {
    final platform = _ForgetPlatform();
    final connection = SharedSessionConnection(platform: platform);
    connection.credential = SharedCredential(
      'tv-test',
      'session',
      'participant',
      'secret',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().add(const Duration(hours: 1)),
      null,
    );
    connection.state = 'reconnecting';
    await connection.forgetSavedPairingLocally();
    expect(platform.deleted, isTrue);
    expect(connection.credential, isNull);
    expect(connection.state, 'not joined');
    connection.dispose();
  });

  test(
    'physical reconnect considers only the saved TV and session over WSS',
    () {
      final saved = SharedCredential(
        'tv-a',
        'session-a',
        'participant-a',
        'secret',
        Uri.parse('wss://192.168.1.5:8766'),
        DateTime.now().add(const Duration(hours: 1)),
        'pin',
      );
      final updated = Uri.parse('wss://192.168.1.9:8766');
      expect(
        matchingRecoveryEndpoints(saved, [
          SharedTvEndpoint('tv-b', 'session-a', updated, 'Other TV'),
          SharedTvEndpoint('tv-a', 'session-b', updated, 'Old session'),
          SharedTvEndpoint(
            'tv-a',
            'session-a',
            Uri.parse('ws://192.168.1.9:8766'),
            'Plaintext',
          ),
          SharedTvEndpoint('tv-a', 'session-a', saved.endpoint, 'Cached'),
          SharedTvEndpoint('tv-a', 'session-a', updated, 'TV'),
          SharedTvEndpoint('tv-a', 'session-a', updated, 'Duplicate'),
        ]),
        [updated],
      );
    },
  );

  test('emulator bridge never switches to an untrusted discovery address', () {
    final saved = SharedCredential(
      'tv-a',
      'session-a',
      'participant-a',
      'secret',
      Uri.parse('wss://10.0.2.2:18766'),
      DateTime.now().add(const Duration(hours: 1)),
      'pin',
    );
    expect(
      matchingRecoveryEndpoints(saved, [
        SharedTvEndpoint(
          'tv-a',
          'session-a',
          Uri.parse('wss://10.0.2.15:8766'),
          'Emulator TV',
        ),
      ]),
      isEmpty,
    );
  });

  test('expired-session discovery checks only the original pinned TV', () {
    final saved = SharedCredential(
      'tv-a',
      'old-session',
      'phone-a',
      'secret',
      Uri.parse('wss://192.168.1.5:8766'),
      DateTime.now().add(const Duration(days: 1)),
      'pin',
    );
    final candidate = Uri.parse('wss://192.168.1.9:8766');
    expect(
      matchingExpirationCheckEndpoints(saved, [
        SharedTvEndpoint('tv-b', 'new-session', candidate, 'Other TV'),
        SharedTvEndpoint('tv-a', 'old-session', candidate, 'Same session'),
        SharedTvEndpoint(
          'tv-a',
          'new-session',
          Uri.parse('ws://192.168.1.9:8766'),
          'Plaintext',
        ),
        SharedTvEndpoint('tv-a', 'new-session', candidate, 'Original TV'),
      ]),
      [candidate],
    );
    expect(
      matchingExpirationCheckEndpoints(
        SharedCredential(
          'tv-a',
          'old-session',
          'phone-a',
          'secret',
          Uri.parse('wss://10.0.2.2:18766'),
          saved.expiresAt,
          'pin',
        ),
        [SharedTvEndpoint('tv-a', 'new-session', candidate, 'Emulator')],
      ),
      isEmpty,
    );
  });

  test('expiration confirmation requires matching TV and saved session', () {
    final saved = SharedCredential(
      'tv-a',
      'old-session',
      'phone-a',
      'secret',
      Uri.parse('wss://192.168.1.5:8766'),
      DateTime.now().add(const Duration(days: 1)),
      'pin',
    );
    final event = <String, dynamic>{
      'type': 'SESSION_EXPIRED',
      'session_id': 'old-session',
      'payload': <String, dynamic>{'tv_id': 'tv-a'},
    };
    expect(matchesSavedSessionExpiration(saved, event), isTrue);
    expect(
      matchesSavedSessionExpiration(saved, {
        ...event,
        'session_id': 'new-session',
      }),
      isFalse,
    );
    expect(
      matchesSavedSessionExpiration(saved, {
        ...event,
        'payload': {'tv_id': 'tv-b'},
      }),
      isFalse,
    );
    expect(
      matchesSavedSessionExpiration(saved, {...event, 'type': 'SESSION_ENDED'}),
      isFalse,
    );
    expect(matchesSavedSessionExpiration(null, event), isFalse);
  });
  Map<String, dynamic> invitation({int? expiry, String? token}) => {
    'protocol_version': 2,
    'type': 'session.invitation',
    'pin_required': true,
    'tv_id': 'tv-test',
    'session_id': 's' * 32,
    'invitation_id': 'i' * 24,
    'endpoint': 'wss://192.168.1.8:8766',
    'cert_sha256': base64Url
        .encode(List<int>.filled(32, 9))
        .replaceAll('=', ''),
    'token':
        token ?? base64Url.encode(List<int>.filled(32, 7)).replaceAll('=', ''),
    'expires_at_ms':
        expiry ??
        DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 10))
            .millisecondsSinceEpoch,
  };

  SharedCredential savedFor(SharedInvitation offer) => SharedCredential(
    offer.tvId,
    offer.sessionId,
    'p' * 24,
    base64Url.encode(List<int>.filled(32, 3)).replaceAll('=', ''),
    offer.endpoint,
    DateTime.now().add(const Duration(hours: 1)),
    offer.certSha256,
  );

  test('saved V2 credential schema survives an in-place app update', () {
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    final before = savedFor(offer);
    final restored = SharedCredential.parse(
      jsonDecode(jsonEncode(before.toJson())) as Map<String, dynamic>,
    );
    expect(restored.tvId, before.tvId);
    expect(restored.sessionId, before.sessionId);
    expect(restored.participantId, before.participantId);
    expect(restored.secret, before.secret);
    expect(restored.endpoint, before.endpoint);
    expect(restored.certSha256, before.certSha256);
  });

  test(
    'unreachable saved TV exits loading without deleting its pairing',
    () async {
      final offer = SharedInvitation.parse(jsonEncode(invitation()));
      final original = savedFor(offer);
      final platform = _PairingPlatform()
        ..saved = SharedCredential(
          original.tvId,
          original.sessionId,
          original.participantId,
          original.secret,
          Uri.parse('wss://127.0.0.1:1'),
          original.expiresAt,
          original.certSha256,
        );
      final connection = SharedSessionConnection(platform: platform);
      await connection.restore();
      expect(connection.state, 'not joined');
      expect(connection.error, contains('Unable to reach your TV'));
      expect(connection.canRetrySavedPairing, isTrue);
      expect(connection.credential, same(platform.saved));
      expect(platform.writes, 0);
      await expectLater(connection.joinQr(offer, '123456'), throwsStateError);
      expect(platform.saved, isNotNull);
      expect(
        platform.writes,
        0,
      ); // A fresh scan must not create a second member.
      connection.dispose();
    },
  );

  test('only the pinned original TV can confirm member revocation', () {
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    final saved = savedFor(offer);
    final event = <String, dynamic>{
      'type': 'PARTICIPANT_REVOKED',
      'session_id': saved.sessionId,
      'participant_id': saved.participantId,
      'payload': <String, dynamic>{
        'tv_id': saved.tvId,
        'participant_id': saved.participantId,
      },
    };
    expect(matchesSavedMemberRevocation(saved, event), isTrue);
    expect(
      matchesSavedMemberRevocation(saved, {
        ...event,
        'session_id': 'other-session',
      }),
      isFalse,
    );
    expect(
      matchesSavedMemberRevocation(saved, {
        ...event,
        'participant_id': 'other-phone',
      }),
      isFalse,
    );
    expect(
      matchesSavedMemberRevocation(saved, {
        ...event,
        'payload': {'tv_id': 'other-tv', 'participant_id': saved.participantId},
      }),
      isFalse,
    );
  });

  test(
    'first pairing is allowed and refreshed same-session QR is allowed',
    () async {
      final platform = _PairingPlatform();
      final connection = SharedSessionConnection(platform: platform);
      final offer = SharedInvitation.parse(jsonEncode(invitation()));
      await connection.checkInvitationPairing(offer);
      platform.saved = savedFor(offer);
      await connection.checkInvitationPairing(
        SharedInvitation.parse(
          jsonEncode({...invitation(), 'invitation_id': 'n' * 24}),
        ),
      );
      expect(connection.credential?.sessionId, offer.sessionId);
      connection.dispose();
    },
  );

  test(
    'other TV and other session are rejected without changing active pairing',
    () async {
      final platform = _PairingPlatform();
      final offer = SharedInvitation.parse(jsonEncode(invitation()));
      final saved = savedFor(offer);
      platform.saved = saved;
      final connection = SharedSessionConnection(platform: platform)
        ..credential = saved
        ..state = 'joined';
      final otherTv = SharedInvitation.parse(
        jsonEncode({...invitation(), 'tv_id': 'different-tv'}),
      );
      final otherSession = SharedInvitation.parse(
        jsonEncode({...invitation(), 'session_id': 'x' * 32}),
      );
      await expectLater(
        connection.checkInvitationPairing(otherTv),
        throwsA(isA<PairingConflictException>()),
      );
      await expectLater(
        connection.checkInvitationPairing(otherSession),
        throwsA(isA<PairingConflictException>()),
      );
      expect(connection.state, 'joined');
      expect(connection.credential, same(saved));
      expect(platform.saved, same(saved));
      expect(platform.writes, 0);
      expect(connection.joinNotice, differentTvPairingMessage);
      connection.dispose();
    },
  );

  test(
    'offline pairing blocks another TV until successful manual unpair',
    () async {
      final platform = _PairingPlatform();
      final offer = SharedInvitation.parse(jsonEncode(invitation()));
      platform.saved = savedFor(offer);
      final connection = SharedSessionConnection(platform: platform);
      final other = SharedInvitation.parse(
        jsonEncode({...invitation(), 'tv_id': 'other-tv'}),
      );
      await expectLater(
        connection.checkInvitationPairing(other),
        throwsA(isA<PairingConflictException>()),
      );
      expect(connection.hasSavedPairing, isTrue);
      await connection.forgetSavedPairingLocally();
      await connection.checkInvitationPairing(other);
      expect(connection.hasSavedPairing, isFalse);
      connection.dispose();
    },
  );

  test(
    'old saved credential remains locked but may check TV expiration',
    () async {
      final platform = _PairingPlatform();
      final offer = SharedInvitation.parse(jsonEncode(invitation()));
      final original = savedFor(offer);
      platform.saved = SharedCredential(
        original.tvId,
        original.sessionId,
        original.participantId,
        original.secret,
        original.endpoint,
        DateTime.now().subtract(const Duration(minutes: 1)),
        original.certSha256,
      );
      final connection = SharedSessionConnection(platform: platform)
        ..credential = platform.saved;
      expect(connection.canRetrySavedPairing, isTrue);
      expect(platform.saved, isNotNull);
      final other = SharedInvitation.parse(
        jsonEncode({...invitation(), 'session_id': 'x' * 32}),
      );
      await expectLater(
        connection.checkInvitationPairing(other),
        throwsA(isA<PairingConflictException>()),
      );
      await connection.forgetSavedPairingLocally();
      await connection.checkInvitationPairing(other);
      connection.dispose();
    },
  );

  test('scan cannot race a pending manual unpair', () async {
    final platform = _PairingPlatform()..delayedDelete = Completer<void>();
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    platform.saved = savedFor(offer);
    final connection = SharedSessionConnection(platform: platform)
      ..credential = platform.saved;
    final forgetting = connection.forgetSavedPairingLocally();
    final other = SharedInvitation.parse(
      jsonEncode({...invitation(), 'tv_id': 'other-tv'}),
    );
    await expectLater(
      connection.checkInvitationPairing(other),
      throwsStateError,
    );
    platform.delayedDelete!.complete();
    await forgetting;
    await connection.checkInvitationPairing(other);
    connection.dispose();
  });

  test('failed unpair keeps the other TV blocked', () async {
    final platform = _PairingPlatform()..failDelete = true;
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    platform.saved = savedFor(offer);
    final connection = SharedSessionConnection(platform: platform)
      ..credential = platform.saved;
    await expectLater(connection.forgetSavedPairingLocally(), throwsStateError);
    final other = SharedInvitation.parse(
      jsonEncode({...invitation(), 'tv_id': 'other-tv'}),
    );
    await expectLater(
      connection.checkInvitationPairing(other),
      throwsA(isA<PairingConflictException>()),
    );
    expect(platform.saved, isNotNull);
    connection.dispose();
  });

  test('unreadable saved pairing fails closed until explicit unpair', () async {
    final platform = _PairingPlatform()..unreadable = true;
    final connection = SharedSessionConnection(platform: platform);
    await connection.restore();
    expect(connection.state, 'pairing recovery required');
    expect(connection.hasSavedPairing, isTrue);
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    await expectLater(
      connection.checkInvitationPairing(offer),
      throwsA(isA<PairingRecoveryException>()),
    );
    await connection.forgetSavedPairingLocally();
    await connection.checkInvitationPairing(offer);
    connection.dispose();
  });

  test('repeated scans cannot start competing joins', () async {
    final platform = _PairingPlatform();
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    final other = SharedInvitation.parse(
      jsonEncode({...invitation(), 'tv_id': 'other-tv'}),
    );
    platform.saved = savedFor(offer);
    platform.delayedRead = Completer<SharedCredential?>();
    final connection = SharedSessionConnection(platform: platform);
    final first = connection.joinQr(other, '123456');
    await expectLater(connection.joinQr(offer, '123456'), throwsStateError);
    platform.delayedRead!.complete(platform.saved);
    await expectLater(first, throwsA(isA<PairingConflictException>()));
    connection.dispose();
  });

  test('late restore cannot revive a manually removed pairing', () async {
    final platform = _PairingPlatform();
    final offer = SharedInvitation.parse(jsonEncode(invitation()));
    final saved = savedFor(offer);
    platform.saved = saved;
    platform.delayedRead = Completer<SharedCredential?>();
    final connection = SharedSessionConnection(platform: platform)
      ..credential = saved;
    final restoring = connection.restore();
    await connection.forgetSavedPairingLocally();
    platform.delayedRead!.complete(saved);
    await restoring;
    expect(connection.credential, isNull);
    expect(platform.saved, isNull);
    connection.dispose();
  });

  test('accepts a current QR invitation with a 256-bit token', () {
    final parsed = SharedInvitation.parse(jsonEncode(invitation()));
    expect(parsed.sessionId, 's' * 32);
    expect(parsed.endpoint.port, 8766);
    expect(V2CertificatePin.valid(parsed.certSha256), isTrue);
    expect(base64Url.decode(base64Url.normalize(parsed.token)), hasLength(32));
  });

  test('uses the supplied expiry without extending it on scan', () {
    final start = DateTime.utc(2026, 1, 1);
    final expires = start.add(const Duration(milliseconds: 600000));
    final raw = jsonEncode(invitation(expiry: expires.millisecondsSinceEpoch));
    final parsed = SharedInvitation.parse(raw, now: start);
    expect(parsed.expiresAt, expires);
    expect(
      parsed.isCurrentAt(expires.subtract(const Duration(milliseconds: 1))),
      isTrue,
    );
    expect(parsed.isCurrentAt(expires), isFalse);
    expect(
      SharedInvitation.parse(
        raw,
        now: expires.subtract(const Duration(milliseconds: 1)),
      ).expiresAt,
      expires,
    );
    expect(
      () => SharedInvitation.parse(raw, now: expires),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(
        raw,
        now: expires.add(const Duration(milliseconds: 1)),
      ),
      throwsFormatException,
    );
  });

  test('rejects a QR that expires between scan and Join', () async {
    final start = DateTime.utc(2020, 1, 1);
    final expires = start.add(const Duration(milliseconds: 600000));
    final parsed = SharedInvitation.parse(
      jsonEncode(invitation(expiry: expires.millisecondsSinceEpoch)),
      now: start,
    );
    final connection = SharedSessionConnection();
    expect(() => connection.joinQr(parsed, '123456'), throwsFormatException);
    connection.dispose();
  });

  test('session QR alone cannot join without a six-digit PIN', () async {
    final parsed = SharedInvitation.parse(jsonEncode(invitation()));
    final connection = SharedSessionConnection();
    expect(() => connection.joinQr(parsed, '12345'), throwsFormatException);
    expect(
      () => connection.joinQr(parsed, 'owner-secret'),
      throwsFormatException,
    );
    connection.dispose();
  });

  test('rejects expired, malformed and untrusted-endpoint invitations', () {
    expect(
      () => SharedInvitation.parse(jsonEncode(invitation(expiry: 1))),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(jsonEncode(invitation(token: 'short'))),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(
        jsonEncode(invitation()..['endpoint'] = 'https://example.com'),
      ),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(
        jsonEncode(invitation()..['endpoint'] = 'ws://192.168.1.8:8765'),
      ),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(
        jsonEncode(invitation()..remove('cert_sha256')),
      ),
      throwsFormatException,
    );
    expect(
      () => SharedInvitation.parse(
        jsonEncode(invitation()..remove('pin_required')),
      ),
      throwsFormatException,
    );
  });

  test('exact certificate pin accepts only matching valid TV identity', () {
    final certificate = _TestCertificate(List<int>.generate(96, (i) => i));
    final pin = base64Url
        .encode(sha256.convert(certificate.der).bytes)
        .replaceAll('=', '');
    final endpoint = Uri.parse('wss://192.168.1.8:8766');
    final now = DateTime.now().toUtc();
    expect(
      V2CertificatePin.matches(
        certificate,
        pin,
        endpoint,
        endpoint.host,
        endpoint.port,
        now,
      ),
      isTrue,
    );
    expect(
      V2CertificatePin.matches(
        certificate,
        'A' * 43,
        endpoint,
        endpoint.host,
        endpoint.port,
        now,
      ),
      isFalse,
    );
    expect(
      V2CertificatePin.matches(
        certificate,
        pin,
        endpoint,
        '192.168.1.9',
        endpoint.port,
        now,
      ),
      isFalse,
    );
    expect(
      V2CertificatePin.matches(
        certificate,
        pin,
        endpoint,
        endpoint.host,
        endpoint.port,
        DateTime.utc(2031),
      ),
      isFalse,
    );
  });

  test(
    'read-only shared queue item keeps TV-assigned position and identity',
    () {
      final item = SharedQueueItem.parse({
        'queue_entry_id': 'tv-entry-1',
        'video_id': 'ki6GPleDNPg',
        'title': 'Reviewed karaoke',
        'channel': 'Karaoke channel',
        'added_by_display_name': 'Phone abc123',
        'position': 0,
      });
      expect(item.id, 'tv-entry-1');
      expect(item.videoId, 'ki6GPleDNPg');
      expect(item.position, 0);
      expect(item.addedById, isEmpty);
      expect(item.singerName, isEmpty);
      final owned = SharedQueueItem.parse({
        'queue_entry_id': 'tv-entry-2',
        'video_id': 'ki6GPleDNPg',
        'title': 'Another karaoke',
        'channel': 'Karaoke channel',
        'added_by_display_name': 'Phone B',
        'added_by_participant_id': 'phone-b',
        'position': 1,
      });
      expect(owned.addedById, 'phone-b');
      final sung = SharedQueueItem.parse({
        'queue_entry_id': 'tv-entry-3',
        'video_id': 'ki6GPleDNPg',
        'title': 'Song',
        'channel': 'Karaoke',
        'added_by_display_name': 'Sam',
        'added_by_participant_id': 'phone-b',
        'singer_name': 'Jamie',
        'position': 2,
      });
      expect(sung.singerName, 'Jamie');
      final names = SharedSessionProjection.parseParticipantNames([
        {'participant_id': 'phone-a', 'nickname': 'Alex'},
        {'participant_id': 'phone-b', 'nickname': 'Sam'},
      ]);
      expect(names['phone-a'], 'Alex');
      expect(names['phone-b'], 'Sam');
      expect(SharedSessionProjection.parseParticipantNames(null), isEmpty);
    },
  );

  test(
    'playback snapshot keeps TV revision, measured position and current title',
    () {
      final view = SharedPlaybackView.parse({
        'playback_revision': 4,
        'playback_id': 'tv-playback-4',
        'playback_state': 'playing',
        'position_ms': 12000,
        'duration_ms': 180000,
        'current': {'title': 'Reviewed karaoke'},
      });
      expect(view.revision, 4);
      expect(view.title, 'Reviewed karaoke');
      expect(view.positionMs, 12000);
      expect(view.status, 'playing');
      final singing = SharedPlaybackView.parse({
        'playback_revision': 5,
        'current': {'title': 'Perfect', 'singer_name': 'Jamie'},
      });
      expect(singing.singerName, 'Jamie');
    },
  );

  test('authoritative profile updates change requester names without changing singer', () {
    final projection = SharedSessionProjection();
    projection.applySnapshot({
      'mode': 'tv_authoritative',
      'queue_revision': 1,
      'upcoming': [
        {
          'queue_entry_id': 'entry-1',
          'video_id': 'ki6GPleDNPg',
          'title': 'Perfect',
          'channel': 'Karaoke',
          'added_by_display_name': 'Alex',
          'added_by_participant_id': 'phone-a',
          'singer_name': 'Sam',
          'position': 0,
        },
      ],
      'participant_profiles': [
        {'participant_id': 'phone-a', 'nickname': 'Alex'},
      ],
      'playback_revision': 0,
      'playback_state': 'idle',
    });
    expect(projection.participantNames['phone-a'], 'Alex');
    expect(
      projection.applySessionUpdate(1, {
        'mode': 'tv_authoritative',
        'participant_profiles': [
          {'participant_id': 'phone-a', 'nickname': 'Jamie'},
        ],
      }),
      isTrue,
    );
    expect(projection.participantNames['phone-a'], 'Jamie');
    expect(projection.upcoming.single.singerName, 'Sam');
    expect(
      projection.applySessionUpdate(1, {
        'mode': 'tv_authoritative',
        'participant_profiles': [],
      }),
      isFalse,
    );
    expect(projection.participantNames['phone-a'], 'Jamie');
  });

  Map<String, dynamic> tvSnapshot(int revision, String videoId) => {
    'mode': 'tv_authoritative',
    'queue_revision': revision,
    'upcoming': [
      {
        'queue_entry_id': 'tv-$revision',
        'video_id': videoId,
        'title': 'TV reviewed karaoke',
        'channel': 'Reviewed channel',
        'added_by_display_name': 'Phone A',
        'position': 0,
      },
    ],
    'playback_revision': revision,
    'playback_id': 'playback-$revision',
    'playback_state': 'paused',
    'position_ms': 12000,
    'duration_ms': 180000,
    'current': {'title': 'TV current song'},
  };

  test(
    'V2 command serialization includes identity, revision and no approval',
    () {
      final command = SharedV2Command.encode(
        type: 'QUEUE_ADD',
        commandId: 'unique-command',
        sessionId: 'session-1',
        participantId: 'phone-1',
        sequence: 42,
        revision: 3,
        payload: {'video_id': 'ki6GPleDNPg'},
      );
      expect(command['protocol_version'], 2);
      expect(command['message_id'], 'unique-command');
      expect(command['session_id'], 'session-1');
      expect(command['participant_id'], 'phone-1');
      expect(command['sequence'], 42);
      expect(command['revision'], 3);
      expect(command['payload'], {'video_id': 'ki6GPleDNPg'});
      expect(command.toString(), isNot(contains('approved')));
      final next = SharedV2Command.encode(
        type: 'NEXT',
        commandId: 'second-command',
        sessionId: 'session-1',
        participantId: 'phone-2',
        sequence: 43,
        revision: 9,
        payload: {'target_playback_id': 'playback-9'},
      );
      expect(next['revision'], 9);
      expect(next['payload'], {'target_playback_id': 'playback-9'});
    },
  );

  test('open karaoke add requires bounded search-result metadata', () {
    final connection = SharedSessionConnection();
    expect(
      () => connection.addVideo('bad-id', 'Song Karaoke', 'Channel'),
      throwsFormatException,
    );
    expect(
      () => connection.addVideo('ki6GPleDNPg', '', 'Channel'),
      throwsFormatException,
    );
    expect(
      () => connection.addVideo('ki6GPleDNPg', 'Song Karaoke', ''),
      throwsFormatException,
    );
    final command = SharedV2Command.encode(
      type: 'QUEUE_ADD',
      commandId: 'open-add',
      sessionId: 'session-1',
      participantId: 'phone-1',
      sequence: 1,
      revision: 0,
      payload: {
        'video_id': 'ki6GPleDNPg',
        'title': 'Song Karaoke',
        'channel': 'Karaoke Channel',
      },
    );
    expect(command['payload'], containsPair('title', 'Song Karaoke'));
    expect(command.toString(), isNot(contains('approved')));
    connection.dispose();
  });

  test('only authoritative TV snapshots replace queue and player view', () {
    final projection = SharedSessionProjection();
    expect(projection.upcoming, isEmpty);
    projection.applySnapshot(tvSnapshot(2, 'ki6GPleDNPg'));
    expect(projection.queueRevision, 2);
    expect(projection.upcoming.single.videoId, 'ki6GPleDNPg');
    expect(projection.playback.title, 'TV current song');
    expect(projection.playback.status, 'paused');
    projection.applyQueue(tvSnapshot(1, 'aS2mCY0o12k'));
    expect(projection.upcoming.single.videoId, 'ki6GPleDNPg');
  });

  test('two phones preserve repeated video IDs as separate queue entries', () {
    final snapshot = {
      ...tvSnapshot(3, 'ki6GPleDNPg'),
      'upcoming': [
        for (var position = 0; position < 3; position++)
          {
            'queue_entry_id': 'repeat-$position',
            'video_id': 'ki6GPleDNPg',
            'title': 'Repeated Karaoke',
            'channel': 'Karaoke Channel',
            'added_by_display_name': 'Phone A',
            'position': position,
          },
      ],
    };
    final phone1 = SharedSessionProjection()..applySnapshot(snapshot);
    final phone2 = SharedSessionProjection()..applySnapshot(snapshot);
    expect(phone1.upcoming.map((entry) => entry.id), [
      'repeat-0',
      'repeat-1',
      'repeat-2',
    ]);
    expect(
      phone2.upcoming.map((entry) => entry.id),
      phone1.upcoming.map((entry) => entry.id),
    );
    expect(
      phone1.upcoming.every((entry) => entry.videoId == 'ki6GPleDNPg'),
      isTrue,
    );
  });

  test('two joined phones apply the ordered TV owner activation event', () {
    final first = SharedSessionProjection();
    final second = SharedSessionProjection();
    final readOnly = {
      ...tvSnapshot(0, 'ki6GPleDNPg'),
      'mode': 'foundation_read_only',
    };
    for (final phone in [first, second]) {
      expect(phone.acceptTvSequence(10), isTrue);
      phone.applySnapshot(readOnly);
      expect(phone.mode, 'foundation_read_only');
      expect(
        phone.applySessionUpdate(11, {'mode': 'tv_authoritative'}),
        isTrue,
      );
      expect(phone.mode, 'tv_authoritative');
      expect(phone.queueRevision, 0);
      expect(phone.playback.revision, 0);
    }
    final add = SharedV2Command.encode(
      type: 'QUEUE_ADD',
      commandId: 'after-activation',
      sessionId: 'session-1',
      participantId: 'phone-1',
      sequence: 1,
      revision: first.queueRevision,
      payload: {'video_id': 'ki6GPleDNPg'},
    );
    expect(add['revision'], 0);
  });

  test(
    'late join and reconnect read the TV authority from a fresh snapshot',
    () {
      final late = SharedSessionProjection()
        ..applySnapshot(tvSnapshot(2, 'ki6GPleDNPg'));
      expect(late.mode, 'tv_authoritative');
      late.reset();
      expect(late.mode, 'foundation_read_only');
      late.applySnapshot(tvSnapshot(2, 'ki6GPleDNPg'));
      expect(late.mode, 'tv_authoritative');
      late.reset(); // SESSION_ENDED invalidates the prior view.
      expect(late.mode, 'foundation_read_only');
    },
  );

  test(
    'delayed or malformed authority updates cannot overwrite newer state',
    () {
      final phone = SharedSessionProjection();
      expect(phone.acceptTvSequence(20), isTrue);
      phone.applySnapshot({
        ...tvSnapshot(3, 'ki6GPleDNPg'),
        'mode': 'foundation_read_only',
      });
      expect(
        phone.applySessionUpdate(22, {'mode': 'tv_authoritative'}),
        isTrue,
      );
      expect(
        phone.applySessionUpdate(21, {'mode': 'foundation_read_only'}),
        isFalse,
      );
      expect(phone.applySessionUpdate(23, {'mode': 'untrusted'}), isFalse);
      expect(phone.mode, 'tv_authoritative');
      expect(phone.lastTvSequence, 22);
    },
  );

  test('stale revision rejection does not mutate TV snapshot cache', () {
    final projection = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(4, 'ki6GPleDNPg'));
    final rejected = SharedCommandResult.fromAck({
      'type': 'COMMAND_ACK',
      'payload': {'accepted': false, 'reason': 'stale_revision'},
    });
    expect(rejected.accepted, isFalse);
    expect(rejected.reason, 'stale_revision');
    expect(projection.queueRevision, 4);
    expect(projection.upcoming.single.videoId, 'ki6GPleDNPg');
  });

  test('reconnection snapshot restores latest TV queue and playback', () {
    final projection = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(1, 'ki6GPleDNPg'));
    projection.applySnapshot(tvSnapshot(5, 'aS2mCY0o12k'));
    expect(projection.queueRevision, 5);
    expect(projection.upcoming.single.videoId, 'aS2mCY0o12k');
    expect(projection.playback.revision, 5);
    expect(projection.playback.positionMs, 12000);
    projection.reset();
    expect(projection.upcoming, isEmpty);
    expect(projection.mode, 'foundation_read_only');
  });

  test('TV restart snapshot replaces an older higher playback revision', () {
    final projection = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(9, 'ki6GPleDNPg'));
    final restored = {
      ...tvSnapshot(7, 'Ee7cb8alwy8'),
      'playback_revision': 0,
      'playback_id': null,
      'playback_state': 'idle',
      'position_ms': 0,
      'duration_ms': 0,
      'current': null,
    };
    projection.applySnapshot(restored);
    expect(projection.queueRevision, 7);
    expect(projection.upcoming.single.videoId, 'Ee7cb8alwy8');
    expect(projection.playback.revision, 0);
    expect(projection.playback.playbackId, isNull);
    expect(projection.playback.status, 'idle');
    final play = SharedV2Command.encode(
      type: 'PLAY',
      commandId: 'fresh-play',
      sessionId: 'session-1',
      participantId: 'phone-1',
      sequence: 10,
      revision: projection.playback.revision,
      payload: {},
    );
    expect(play['revision'], 0);
  });

  test('two reconnected phones converge on one authoritative TV snapshot', () {
    final phone1 = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(5, 'ki6GPleDNPg'));
    final phone2 = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(11, 'aS2mCY0o12k'));
    final tv = {
      ...tvSnapshot(7, 'Ee7cb8alwy8'),
      'playback_revision': 0,
      'playback_id': null,
      'playback_state': 'idle',
      'position_ms': 0,
      'duration_ms': 0,
      'current': null,
    };
    phone1.applySnapshot(tv);
    phone2.applySnapshot(tv);
    expect(phone1.queueRevision, phone2.queueRevision);
    expect(phone1.playback.revision, phone2.playback.revision);
    expect(phone1.upcoming.single.videoId, phone2.upcoming.single.videoId);
    final rejected = SharedCommandResult.fromAck({
      'type': 'COMMAND_ACK',
      'payload': {'accepted': false, 'reason': 'stale_playback_revision'},
    });
    expect(rejected.accepted, isFalse);
    expect(rejected.reason, 'stale_playback_revision');
    phone2.applySnapshot(tv);
    expect(phone2.playback.revision, 0);
  });

  test('older snapshot cannot replace a newer playback broadcast', () {
    final phone = SharedSessionProjection();
    expect(phone.acceptTvSequence(20), isTrue);
    phone.applySnapshot(tvSnapshot(9, 'ki6GPleDNPg'));
    expect(phone.acceptTvSequence(22), isTrue);
    phone.applyPlayback({
      ...tvSnapshot(9, 'ki6GPleDNPg'),
      'playback_revision': 10,
    });
    expect(phone.acceptTvSequence(21), isFalse);
    expect(phone.playback.revision, 10);
    expect(phone.acceptTvSequence(23), isTrue);
    phone.applySnapshot({
      ...tvSnapshot(9, 'ki6GPleDNPg'),
      'playback_revision': 10,
    });
    expect(phone.playback.revision, 10);
    expect(phone.acceptTvSequence(23), isFalse); // Duplicate snapshot.
  });

  test('reconnected phones accept a lower TV revision on a new socket', () {
    final first = SharedSessionProjection();
    final second = SharedSessionProjection();
    for (final phone in [first, second]) {
      expect(phone.acceptTvSequence(90), isTrue);
      phone.applySnapshot({
        ...tvSnapshot(9, 'ki6GPleDNPg'),
        'playback_revision': 17,
      });
      phone.reset();
      expect(phone.acceptTvSequence(1), isTrue);
      phone.applySnapshot({
        ...tvSnapshot(9, 'ki6GPleDNPg'),
        'playback_revision': 4,
      });
      expect(phone.playback.revision, 4);
      expect(phone.queueRevision, 9);
    }
    // Play, Pause, Seek and Next each use the revision confirmed by the TV.
    for (final type in ['PLAY', 'PAUSE', 'SEEK', 'NEXT']) {
      final sender = type == 'PLAY' || type == 'SEEK' ? first : second;
      final command = SharedV2Command.encode(
        type: type,
        commandId: 'command-$type',
        sessionId: 'session-1',
        participantId: type == 'PLAY' || type == 'SEEK' ? 'phone-1' : 'phone-2',
        sequence: 100 + sender.playback.revision,
        revision: sender.playback.revision,
        payload: {'target_playback_id': sender.playback.playbackId},
      );
      expect(command['revision'], sender.playback.revision);
      final nextRevision = sender.playback.revision + 1;
      for (final phone in [first, second]) {
        expect(phone.acceptTvSequence(2 + nextRevision), isTrue);
        phone.applyPlayback({
          ...tvSnapshot(9, 'ki6GPleDNPg'),
          'playback_revision': nextRevision,
        });
      }
      expect(first.playback.revision, second.playback.revision);
    }
    expect(first.playback.revision, 8);
    expect(first.acceptTvSequence(2), isFalse);
    expect(first.playback.revision, 8);
  });

  test('V2 command serializer rejects retired V1 message types', () {
    final v2 = SharedSessionProjection()
      ..applySnapshot(tvSnapshot(1, 'ki6GPleDNPg'));
    SharedV2Command.encode(
      type: 'PAUSE',
      commandId: 'pause-1',
      sessionId: 'session-1',
      participantId: 'phone-1',
      sequence: 1,
      revision: v2.playback.revision,
      payload: {'target_playback_id': v2.playback.playbackId},
    );
    expect(v2.upcoming, hasLength(1));
    expect(
      () => SharedV2Command.encode(
        type: 'youtube.load',
        commandId: 'v1',
        sessionId: 'session-1',
        participantId: 'phone-1',
        sequence: 2,
        revision: 1,
        payload: {},
      ),
      throwsFormatException,
    );
  });
}

class _TestCertificate implements X509Certificate {
  _TestCertificate(List<int> bytes) : der = Uint8List.fromList(bytes);
  @override
  final Uint8List der;
  @override
  DateTime get startValidity => DateTime.utc(2020);
  @override
  DateTime get endValidity => DateTime.utc(2030);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
