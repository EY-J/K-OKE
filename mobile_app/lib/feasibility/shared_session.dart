import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
List<int> _randomBytes(int count) =>
    List<int>.generate(count, (_) => Random.secure().nextInt(256));

@visibleForTesting
Duration v2ReconnectDelay(int attempt, {int jitterMilliseconds = 0}) {
  final step = max(0, min(attempt, 5));
  return Duration(
    seconds: const [2, 4, 8, 16, 30, 30][step],
    milliseconds: max(0, min(jitterMilliseconds, 999)),
  );
}

String _mac(List<int> key, String text) =>
    _b64(Hmac(sha256, key).convert(utf8.encode(text)).bytes);

/// Exact-certificate pin for the local self-signed TV identity. No CA trust fallback.
class V2CertificatePin {
  static bool valid(String? value) {
    if (value == null || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value)) {
      return false;
    }
    try {
      return base64Url.decode(base64Url.normalize(value)).length == 32;
    } catch (_) {
      return false;
    }
  }

  static bool matches(
    X509Certificate certificate,
    String expected,
    Uri endpoint,
    String host,
    int port,
    DateTime now,
  ) {
    if (!valid(expected) ||
        host != endpoint.host ||
        port != endpoint.port ||
        now.isBefore(certificate.startValidity) ||
        !now.isBefore(certificate.endValidity)) {
      return false;
    }
    return _b64(sha256.convert(certificate.der).bytes) == expected;
  }
}

class SharedInvitation {
  SharedInvitation(
    this.tvId,
    this.sessionId,
    this.invitationId,
    this.endpoint,
    this.token,
    this.expiresAt,
    this.certSha256,
  );
  final String tvId;
  final String sessionId;
  final String invitationId;
  final Uri endpoint;
  final String token;
  final DateTime expiresAt;
  final String certSha256;

  bool isCurrentAt(DateTime instant) => instant.toUtc().isBefore(expiresAt);

  static SharedInvitation parse(String raw, {DateTime? now}) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final endpoint = Uri.tryParse(data['endpoint'] as String? ?? '');
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      data['expires_at_ms'] as int? ?? 0,
      isUtc: true,
    );
    final token = data['token'] as String? ?? '';
    if (data['protocol_version'] != 2 ||
        data['type'] != 'session.invitation' ||
        data['pin_required'] != true ||
        endpoint == null ||
        endpoint.scheme != 'wss' ||
        endpoint.host.isEmpty ||
        !V2CertificatePin.valid(data['cert_sha256'] as String?) ||
        (data['tv_id'] as String? ?? '').isEmpty ||
        !RegExp(r'^[A-Za-z0-9_-]{24,80}$')
            .hasMatch(data['session_id'] as String? ?? '') ||
        !RegExp(r'^[A-Za-z0-9_-]{16,80}$')
            .hasMatch(data['invitation_id'] as String? ?? '') ||
        base64Url.decode(base64Url.normalize(token)).length != 32 ||
        !(now ?? DateTime.now()).toUtc().isBefore(expiry)) {
      throw const FormatException('Invalid or expired shared-session QR');
    }
    return SharedInvitation(
      data['tv_id'] as String,
      data['session_id'] as String,
      data['invitation_id'] as String,
      endpoint,
      token,
      expiry,
      data['cert_sha256'] as String,
    );
  }
}

class SingerInvitation {
  const SingerInvitation(
    this.qr,
    this.pin,
    this.expiresAt,
    this.connectionGeneration,
  );

  final String qr;
  final String pin;
  final DateTime expiresAt;
  final int connectionGeneration;
}

class SharedTvEndpoint {
  SharedTvEndpoint(this.tvId, this.sessionId, this.endpoint, this.name);
  final String tvId;
  final String sessionId;
  final Uri endpoint;
  final String name;
}

class SharedQueueItem {
  const SharedQueueItem(
    this.id,
    this.videoId,
    this.title,
    this.channel,
    this.addedByName,
    this.position, [
    this.artist = '',
    this.addedById = '',
    this.singerName = '',
  ]);
  final String id;
  final String videoId;
  final String title;
  final String channel;
  final String addedByName;
  final int position;
  final String artist;
  final String addedById;
  final String singerName;

  static SharedQueueItem parse(Map<String, dynamic> data) => SharedQueueItem(
    data['queue_entry_id'] as String,
    data['video_id'] as String,
    data['title'] as String,
    data['channel'] as String,
    data['added_by_display_name'] as String,
    data['position'] as int,
    data['artist'] as String? ?? '',
    data['added_by_participant_id'] as String? ?? '',
    data['singer_name'] as String? ?? '',
  );
}

class SharedPlayedSong {
  const SharedPlayedSong({
    required this.playbackId,
    required this.videoId,
    required this.title,
    required this.artist,
    required this.channel,
    required this.playedAtMs,
    required this.durationMs,
    this.metadataFetchedAtMs = 0,
  });
  final String playbackId;
  final String videoId;
  final String title;
  final String artist;
  final String channel;
  final int playedAtMs;
  final int durationMs;
  final int metadataFetchedAtMs;

  static SharedPlayedSong parse(Map<String, dynamic> item) {
    final id = item['playback_id'];
    final video = item['video_id'];
    final title = item['title'];
    final artist = item['artist'];
    final channel = item['channel'];
    final played = item['played_at_ms'];
    final duration = item['duration_ms'];
    final fetched = item['metadata_fetched_at_ms'];
    if (id is! String ||
        id.isEmpty ||
        video is! String ||
        !(RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(video) ||
            (video.isEmpty && title == '')) ||
        title is! String ||
        (title.isEmpty && video.isNotEmpty) ||
        artist is! String ||
        channel is! String ||
        played is! int ||
        played < 0 ||
        duration is! int ||
        duration < 0 ||
        (fetched != null && (fetched is! int || fetched < 0))) {
      throw const FormatException('Invalid TV history entry');
    }
    return SharedPlayedSong(
      playbackId: id,
      videoId: video,
      title: title,
      artist: artist,
      channel: channel,
      playedAtMs: played,
      durationMs: duration,
      metadataFetchedAtMs: fetched is int ? fetched : 0,
    );
  }
}

class SharedPlaybackView {
  const SharedPlaybackView(
    this.revision,
    this.playbackId,
    this.title,
    this.status,
    this.positionMs,
    this.durationMs, [
    this.artist = '',
    this.channel = '',
    this.singerName = '',
    this.observedAt,
  ]);
  final int revision;
  final String? playbackId;
  final String? title;
  final String status;
  final int positionMs;
  final int durationMs;
  final String artist;
  final String channel;
  final String singerName;
  final DateTime? observedAt;

  static SharedPlaybackView parse(Map<String, dynamic> payload) {
    final revision = payload['playback_revision'] as int? ?? 0;
    final position = payload['position_ms'] as int? ?? 0;
    final duration = payload['duration_ms'] as int? ?? 0;
    if (revision < 0 || position < 0 || duration < 0) {
      throw const FormatException('Invalid shared playback snapshot');
    }
    final current = payload['current'] as Map?;
    return SharedPlaybackView(
      revision,
      payload['playback_id'] as String?,
      current?['title'] as String?,
      (payload['playback_state'] ?? payload['status']) as String? ?? 'idle',
      position,
      duration,
      current?['artist'] as String? ?? '',
      current?['channel'] as String? ?? '',
      current?['singer_name'] as String? ?? '',
      DateTime.now(),
    );
  }
}

class SharedCredential {
  SharedCredential(
    this.tvId,
    this.sessionId,
    this.participantId,
    this.secret,
    this.endpoint,
    this.expiresAt,
    this.certSha256,
  );
  final String tvId;
  final String sessionId;
  final String participantId;
  final String secret;
  final Uri endpoint;
  final DateTime expiresAt;
  final String? certSha256;

  Map<String, dynamic> toJson() => {
    'version': 2,
    'tv_id': tvId,
    'session_id': sessionId,
    'participant_id': participantId,
    'secret': secret,
    'endpoint': endpoint.toString(),
    'cert_sha256': certSha256,
    'expires_at_ms': expiresAt.millisecondsSinceEpoch,
  };

  static SharedCredential parse(Map<String, dynamic> data) {
    final endpoint = Uri.tryParse(data['endpoint'] as String? ?? '');
    final secret = data['secret'] as String? ?? '';
    if (data['version'] != 2 ||
        endpoint == null ||
        !['ws', 'wss'].contains(endpoint.scheme) ||
        endpoint.host.isEmpty ||
        (endpoint.scheme == 'wss' &&
            !V2CertificatePin.valid(data['cert_sha256'] as String?)) ||
        !RegExp(r'^[A-Za-z0-9_-]{16,80}$')
            .hasMatch(data['session_id'] as String? ?? '') ||
        !RegExp(r'^[A-Za-z0-9_-]{16,80}$')
            .hasMatch(data['participant_id'] as String? ?? '') ||
        (data['tv_id'] as String? ?? '').isEmpty ||
        base64Url.decode(base64Url.normalize(secret)).length != 32) {
      throw const FormatException('Invalid shared credential');
    }
    return SharedCredential(
      data['tv_id'] as String,
      data['session_id'] as String,
      data['participant_id'] as String,
      secret,
      endpoint,
      DateTime.fromMillisecondsSinceEpoch(
        data['expires_at_ms'] as int? ?? 0,
        isUtc: true,
      ),
      data['cert_sha256'] as String?,
    );
  }
}

class SharedSessionPlatform {
  const SharedSessionPlatform();
  static const _channel = MethodChannel('com.koke.mobile/v2_secure');

  Future<SharedCredential?> read() async {
    final raw = await _channel.invokeMethod<String>('read');
    if (raw == null) return null;
    try {
      return SharedCredential.parse(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      throw const FormatException(
        'Saved TV pairing is unreadable. Unpair to recover.',
      );
    }
  }

  Future<void> write(SharedCredential credential) =>
      _channel.invokeMethod<void>('write', jsonEncode(credential.toJson()));
  Future<void> delete() => _channel.invokeMethod<void>('delete');
  Future<String> decryptJoin(
    String secret,
    String transcript,
    String sealed,
  ) async => (await _channel.invokeMethod<String>('decryptJoin', {
    'secret': secret,
    'transcript': transcript,
    'sealed': sealed,
  }))!;

  Future<List<SharedTvEndpoint>> discover() async {
    final items = await _channel.invokeListMethod<dynamic>('discover') ?? [];
    return items
        .whereType<Map>()
        .map(
          (item) => SharedTvEndpoint(
            item['tvId'] as String? ?? '',
            item['sessionId'] as String? ?? '',
            Uri.parse(item['endpoint'] as String),
            item['name'] as String? ?? 'K-OKE TV',
          ),
        )
        .where((item) => item.tvId.isNotEmpty && item.sessionId.isNotEmpty)
        .toList();
  }
}

/// NSD supplies locations only. Saved TV/session identity and the pinned TLS
/// certificate still authenticate every candidate before credentials are sent.
List<Uri> matchingRecoveryEndpoints(
  SharedCredential saved,
  Iterable<SharedTvEndpoint> discovered,
) {
  // The emulator bridge is a host ADB mapping, not a discoverable LAN address.
  if (saved.endpoint.host == '10.0.2.2') return const [];
  return discovered
      .where(
        (item) =>
            item.tvId == saved.tvId &&
            item.sessionId == saved.sessionId &&
            item.endpoint.scheme == 'wss' &&
            item.endpoint.host.isNotEmpty &&
            item.endpoint != saved.endpoint,
      )
      .map((item) => item.endpoint)
      .toSet()
      .toList();
}

/// A new session from the same TV may confirm expiry over the saved TLS pin.
/// Discovery alone never authorizes deletion of a saved pairing.
List<Uri> matchingExpirationCheckEndpoints(
  SharedCredential saved,
  Iterable<SharedTvEndpoint> discovered,
) {
  if (saved.endpoint.host == '10.0.2.2') return const [];
  return discovered
      .where(
        (item) =>
            item.tvId == saved.tvId &&
            item.sessionId != saved.sessionId &&
            item.endpoint.scheme == 'wss' &&
            item.endpoint.host.isNotEmpty &&
            item.endpoint != saved.endpoint,
      )
      .map((item) => item.endpoint)
      .toSet()
      .toList();
}

bool matchesSavedSessionExpiration(
  SharedCredential? saved,
  Map<String, dynamic> event,
) =>
    saved != null &&
    event['type'] == 'SESSION_EXPIRED' &&
    event['session_id'] == saved.sessionId &&
    (event['payload'] as Map?)?['tv_id'] == saved.tvId;

bool matchesSavedMemberRevocation(
  SharedCredential? saved,
  Map<String, dynamic> event,
) =>
    saved != null &&
    event['type'] == 'PARTICIPANT_REVOKED' &&
    event['session_id'] == saved.sessionId &&
    event['participant_id'] == saved.participantId &&
    (event['payload'] as Map?)?['tv_id'] == saved.tvId &&
    (event['payload'] as Map?)?['participant_id'] == saved.participantId;

/// TV-owned V2 commands use this envelope; caller metadata is never approval.
class SharedV2Command {
  static const queueTypes = <String>{
    'QUEUE_ADD',
    'QUEUE_REMOVE',
    'QUEUE_REORDER',
    'QUEUE_CLEAR',
  };
  static const playbackTypes = <String>{
    'PLAY',
    'PAUSE',
    'SEEK',
    'REPLAY',
    'NEXT',
    'STOP',
  };

  static Map<String, dynamic> encode({
    required String type,
    required String commandId,
    required String sessionId,
    required String participantId,
    required int sequence,
    required int revision,
    required Map<String, dynamic> payload,
  }) {
    if (!(queueTypes.contains(type) || playbackTypes.contains(type)) ||
        !RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(commandId) ||
        sequence < 0 ||
        revision < 0) {
      throw const FormatException('Invalid shared command');
    }
    return {
      'protocol_version': 2,
      'type': type,
      'message_id': commandId,
      'session_id': sessionId,
      'participant_id': participantId,
      'sequence': sequence,
      'revision': revision,
      'payload': payload,
    };
  }
}

class SharedCommandResult {
  const SharedCommandResult(this.accepted, this.reason);
  final bool accepted;
  final String reason;

  static SharedCommandResult fromAck(Map<String, dynamic> message) {
    final payload = Map<String, dynamic>.from(message['payload'] as Map);
    final accepted = payload['accepted'];
    final reason = payload['reason'];
    if (message['type'] != 'COMMAND_ACK' ||
        accepted is! bool ||
        reason is! String) {
      throw const FormatException('Invalid TV command acknowledgment');
    }
    return SharedCommandResult(accepted, reason);
  }
}

/// Only TV messages update this cache; command sends never mutate it locally.
class SharedSessionProjection {
  int lastTvSequence = -1;
  int queueRevision = 0;
  List<SharedQueueItem> upcoming = const [];
  SharedPlaybackView playback = const SharedPlaybackView(
    0,
    null,
    null,
    'idle',
    0,
    0,
  );
  String mode = 'foundation_read_only';
  bool inviteSupported = false;
  Map<String, String> participantNames = const {};

  void reset() {
    lastTvSequence = -1;
    queueRevision = 0;
    upcoming = const [];
    playback = const SharedPlaybackView(0, null, null, 'idle', 0, 0);
    mode = 'foundation_read_only';
    inviteSupported = false;
    participantNames = const {};
  }

  /// TV messages on one socket are ordered by the TV's event sequence.
  /// Reset this with the projection when a new authenticated socket connects.
  bool acceptTvSequence(int? sequence) {
    if (sequence == null || sequence < 0 || sequence <= lastTvSequence) {
      return false;
    }
    lastTvSequence = sequence;
    return true;
  }

  /// A TV-authenticated owner change may alter write authority without a queue edit.
  bool applySessionUpdate(int? sequence, Map<String, dynamic> payload) {
    final receivedMode = payload['mode'];
    if (receivedMode != 'tv_authoritative' &&
        receivedMode != 'foundation_read_only') {
      return false;
    }
    if (!acceptTvSequence(sequence)) return false;
    mode = receivedMode as String;
    if (payload.containsKey('can_invite')) {
      inviteSupported = payload['can_invite'] == true;
    }
    if (payload['participant_profiles'] is List) {
      participantNames = parseParticipantNames(payload['participant_profiles']);
    }
    return true;
  }

  static Map<String, String> parseParticipantNames(Object? raw) {
    if (raw is! List) return const {};
    final result = <String, String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final id = item['participant_id'];
      final name = item['nickname'];
      if (id is String &&
          name is String &&
          name.trim().isNotEmpty &&
          name.length <= 20) {
        result[id] = name;
      }
    }
    return Map.unmodifiable(result);
  }

  void applyQueue(Map<String, dynamic> payload) {
    final revision = payload['queue_revision'] as int?;
    final raw = payload['upcoming'] as List?;
    if (revision == null ||
        revision < queueRevision ||
        raw == null ||
        raw.length > 30) {
      return;
    }
    final items = raw
        .map(
          (item) =>
              SharedQueueItem.parse(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    if (items.indexed.any((pair) => pair.$1 != pair.$2.position)) return;
    queueRevision = revision;
    upcoming = List.unmodifiable(items);
  }

  void applyPlayback(Map<String, dynamic> payload) {
    final latest = SharedPlaybackView.parse(payload);
    if (latest.revision >= playback.revision) playback = latest;
  }

  void applySnapshot(Map<String, dynamic> payload) {
    // A requested TV snapshot replaces the old connection's cache, even when a
    // TV restart or new session has a lower revision. Broadcasts stay monotonic.
    final revision = payload['queue_revision'];
    final raw = payload['upcoming'];
    if (revision is! int || revision < 0 || raw is! List || raw.length > 30) {
      throw const FormatException('Invalid shared session snapshot');
    }
    final items = raw
        .map(
          (item) =>
              SharedQueueItem.parse(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    if (items.indexed.any((pair) => pair.$1 != pair.$2.position)) {
      throw const FormatException('Invalid shared queue order');
    }
    final latestPlayback = SharedPlaybackView.parse(payload);
    final receivedMode = payload['mode'];
    if (receivedMode is! String) {
      throw const FormatException('Invalid shared session mode');
    }
    queueRevision = revision;
    upcoming = List.unmodifiable(items);
    playback = latestPlayback;
    mode = receivedMode;
    inviteSupported = payload['can_invite'] == true;
    participantNames = parseParticipantNames(payload['participant_profiles']);
  }
}

/// Separate V2 socket. It never sends V1 queue or playback messages.
const differentTvPairingMessage =
    'Already connected to another TV. Please unpair first before connecting to a different TV.';
const unreadableTvPairingMessage =
    'Saved TV pairing cannot be read. Unpair before connecting to another TV.';

class PairingConflictException implements Exception {
  const PairingConflictException();
  @override
  String toString() => differentTvPairingMessage;
}

class PairingRecoveryException implements Exception {
  const PairingRecoveryException();
  @override
  String toString() => unreadableTvPairingMessage;
}

class SharedSessionConnection extends ChangeNotifier {
  SharedSessionConnection({SharedSessionPlatform? platform})
    : platform = platform ?? const SharedSessionPlatform();
  final SharedSessionPlatform platform;
  WebSocket? _socket;
  HttpClient? _httpClient;
  SharedCredential? credential;
  Completer<Map<String, dynamic>>? _waiting;
  String? _waitingType;
  String? _waitingMessageId;
  final _pendingCommands = <String, Completer<SharedCommandResult>>{};
  final _pendingSnapshots = <String, Completer<bool>>{};
  ({String id, Completer<Map<String, dynamic>> result})? _pendingInvitation;
  Future<void> _mutationTail = Future<void>.value();
  bool _hasSnapshot = false;
  List<SharedPlayedSong> _history = const [];
  int _historyRevision = 0;
  int _historyLastSequence = -1;
  String? _historySessionId;
  bool _historySynchronized = false;
  Timer? _heartbeat;
  Timer? _retry;
  bool _resuming = false;
  Future<void>? _resumeOperation;
  Future<void>? _expirationOperation;
  bool _joining = false;
  bool _unpairing = false;
  bool _storedPairingUnreadable = false;
  int _pairingEpoch = 0;
  Future<void> _storageTail = Future<void>.value();
  String? joinNotice;
  DateTime? _lastUserActivitySignal;
  bool get hasSavedPairing => credential != null || _storedPairingUnreadable;
  int _attempt = 0;
  int _sequence = 0;
  int _connectionGeneration = 0;
  final String _diagnosticClientId = _b64(_randomBytes(5));
  bool _closed = false;

  Future<void> _storedMutation(Future<void> Function() change) {
    final operation = _storageTail.then((_) => change());
    _storageTail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _writeCredential(SharedCredential value, int epoch) =>
      _storedMutation(() async {
        if (_pairingEpoch != epoch || _closed) {
          throw StateError('Pairing changed during connection');
        }
        await platform.write(value);
      });

  Future<void> _deleteCredential() => _storedMutation(platform.delete);

  void _diag(String event, Map<String, Object?> values) {
    if (!kDebugMode) return;
    final fields = values.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join(' ');
    debugPrint(
      'KOKE_V2_DIAG ts=${DateTime.now().toUtc().toIso8601String()} '
      'device=phone client=$_diagnosticClientId generation=$_connectionGeneration '
      'event=$event $fields',
    );
  }

  String _safeReason(Object? value) => (value is String ? value : 'unknown')
      .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  String state = 'not joined';
  String? error;
  int onlineParticipants = 0;
  final projection = SharedSessionProjection();
  int get queueRevision => projection.queueRevision;
  List<SharedQueueItem> get upcoming => projection.upcoming;
  SharedPlaybackView get playback => projection.playback;
  List<SharedPlayedSong> get recentHistory => _history;
  bool get historySynchronized => _historySynchronized;
  String? get historySessionId => _historySessionId;
  int get historyRevision => _historyRevision;
  String get mode => projection.mode;
  bool get canWrite =>
      state == 'joined' && _hasSnapshot && mode == 'tv_authoritative';
  bool get canInvite => canWrite && projection.inviteSupported;

  bool canShareInvitation(SingerInvitation invitation) =>
      canInvite &&
      invitation.connectionGeneration == _connectionGeneration &&
      DateTime.now().isBefore(invitation.expiresAt);

  String? get participantId => credential?.participantId;
  String? get nickname => projection.participantNames[participantId];
  String? requesterName(SharedQueueItem item) {
    if (item.addedById.isEmpty) return null;
    final current = projection.participantNames[item.addedById];
    if (current != null) return current;
    // New entries carry the TV-resolved name at insertion. Older generated
    // labels such as "Phone abc123" do not identify a chosen nickname.
    final stored = item.addedByName;
    return stored.isNotEmpty && !stored.startsWith('Phone ') ? stored : null;
  }

  bool get hasAuthoritativeSnapshot => state == 'joined' && _hasSnapshot;
  bool get isReconnectionAttemptActive => _resuming;
  bool get canRetrySavedPairing {
    final saved = credential;
    return !_closed &&
        saved != null &&
        state != 'joined' &&
        state != 'joining' &&
        state != 'session ended' &&
        state != 'rejected' &&
        state != 'secure re-pair required' &&
        saved.endpoint.scheme == 'wss' &&
        V2CertificatePin.valid(saved.certSha256);
  }

  /// Presents a local QR validation failure without changing pairing credentials.
  void reportJoinValidationError({
    required bool expired,
    bool invalidPin = false,
  }) {
    if (_closed || state == 'joined') return;
    state = 'join failed';
    error = invalidPin
        ? 'Enter the six-digit PIN shown on the TV'
        : expired
        ? 'Shared-session QR expired; scan the current TV QR'
        : 'Invalid or expired shared-session QR';
    notifyListeners();
  }

  Future<void> restore() async {
    final epoch = _pairingEpoch;
    try {
      final saved = await platform.read();
      if (epoch != _pairingEpoch || _closed || _joining || credential != null) {
        return;
      }
      credential = saved;
    } catch (_) {
      if (epoch != _pairingEpoch || _closed) return;
      _storedPairingUnreadable = true;
      state = 'pairing recovery required';
      error = unreadableTvPairingMessage;
      notifyListeners();
      return;
    }
    if (credential == null) return;
    if (credential!.endpoint.scheme != 'wss' ||
        !V2CertificatePin.valid(credential!.certSha256)) {
      state = 'secure re-pair required';
      error = 'Scan a new secure TV QR to replace the old V2 connection.';
      notifyListeners();
      return;
    }
    // Even an old member credential may receive a TV-authenticated expiry
    // response. A failed resume still keeps the saved pairing locked.
    await _resume();
  }

  Future<void> checkInvitationPairing(SharedInvitation invitation) async {
    if (_unpairing) throw StateError('Unpair is in progress');
    if (_storedPairingUnreadable) throw const PairingRecoveryException();
    SharedCredential? saved;
    final epoch = _pairingEpoch;
    try {
      saved = await platform.read();
    } catch (_) {
      if (epoch != _pairingEpoch) throw StateError('Pairing changed');
      _storedPairingUnreadable = true;
      state = 'pairing recovery required';
      error = unreadableTvPairingMessage;
      notifyListeners();
      throw const PairingRecoveryException();
    }
    if (epoch != _pairingEpoch || _closed || _unpairing) {
      throw StateError('Pairing changed');
    }
    if (credential != null && saved == null) {
      _storedPairingUnreadable = true;
      state = 'pairing recovery required';
      error = unreadableTvPairingMessage;
      notifyListeners();
      throw const PairingRecoveryException();
    }
    if (credential != null &&
        saved != null &&
        (credential!.tvId != saved.tvId ||
            credential!.sessionId != saved.sessionId)) {
      _storedPairingUnreadable = true;
      state = 'pairing recovery required';
      error = unreadableTvPairingMessage;
      notifyListeners();
      throw const PairingRecoveryException();
    }
    credential ??= saved;
    if (saved != null &&
        saved.tvId == invitation.tvId &&
        saved.sessionId != invitation.sessionId) {
      // A different session on the same TV is only accepted after the old
      // pinned TV explicitly confirms that the saved session expired.
      if (state != 'joined') await _resume();
      if (_expirationOperation case final expiring?) await expiring;
      if (credential == null) return;
    }
    if (saved != null &&
        (saved.tvId != invitation.tvId ||
            saved.sessionId != invitation.sessionId)) {
      joinNotice = differentTvPairingMessage;
      notifyListeners();
      throw const PairingConflictException();
    }
    joinNotice = null;
    notifyListeners();
  }

  Future<void> joinQr(
    SharedInvitation invitation,
    String participantPin,
  ) async {
    if (_joining) throw StateError('Connection already in progress');
    _joining = true;
    try {
      if (!RegExp(r'^[0-9]{6}$').hasMatch(participantPin)) {
        throw const FormatException('Enter the six-digit PIN shown on the TV');
      }
      if (!invitation.isCurrentAt(DateTime.now())) {
        throw const FormatException(
          'Shared-session QR expired; scan the current TV QR',
        );
      }
      await checkInvitationPairing(invitation);
      if (_resumeOperation case final resuming?) {
        await resuming;
        await checkInvitationPairing(invitation);
      }
      if (credential?.tvId == invitation.tvId &&
          credential?.sessionId == invitation.sessionId &&
          state != 'joined') {
        await _resume();
        if (credential != null && state != 'joined') {
          throw StateError('Saved TV pairing could not reconnect. Try again.');
        }
        await checkInvitationPairing(invitation);
      }
      if (state == 'joined') return;
      _retry?.cancel();
      _retry = null;
      await _join(
        invitation.endpoint,
        invitation.tvId,
        invitation.sessionId,
        'qr',
        invitation.invitationId,
        invitation.token,
        invitation.certSha256,
        participantPin,
      );
    } finally {
      _joining = false;
    }
  }

  Future<void> joinCode(
    Uri endpoint,
    String displayedCode, {
    String? expectedTvId,
    String? expectedSessionId,
  }) async {
    throw const FormatException(
      'Code joining is paused until the TV certificate can be authenticated. Scan its secure QR.',
    );
  }

  Future<void> _connect(Uri endpoint, String? pin) async {
    if (endpoint.scheme != 'wss' || !V2CertificatePin.valid(pin)) {
      throw StateError('Secure TV identity required');
    }
    final previousSocket = _socket;
    _socket = null;
    if (previousSocket != null) {
      try {
        await previousSocket.close().timeout(const Duration(seconds: 2));
      } on TimeoutException {
        // A half-open old socket must not block a new pinned connection.
      }
    }
    _httpClient?.close(force: true);
    _httpClient = null;
    final client = HttpClient(
      context: SecurityContext(withTrustedRoots: false),
    );
    var certificateMismatch = false;
    client.badCertificateCallback = (certificate, host, port) {
      final matched = V2CertificatePin.matches(
        certificate,
        pin!,
        endpoint,
        host,
        port,
        DateTime.now().toUtc(),
      );
      if (!matched) certificateMismatch = true;
      return matched;
    };
    _httpClient = client;
    late final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        endpoint.toString(),
        customClient: client,
      ).timeout(const Duration(seconds: 6));
    } catch (_) {
      client.close(force: true);
      if (identical(_httpClient, client)) _httpClient = null;
      if (certificateMismatch) {
        throw StateError('TV certificate changed; scan a new secure QR');
      }
      rethrow;
    }
    _socket = socket;
    _connectionGeneration++;
    _diag('socket_connected', {
      'local_playback_rev': playback.revision,
      'queue_rev': queueRevision,
    });
    socket.listen(
      (raw) => _receive(socket, raw),
      onDone: () => _lost(socket),
      onError: (_) => _lost(socket),
      cancelOnError: true,
    );
  }

  Future<Map<String, dynamic>> _request(
    String type,
    Map<String, dynamic> payload,
    String response,
  ) async {
    final completer = Completer<Map<String, dynamic>>();
    final messageId = _b64(_randomBytes(16));
    _waiting = completer;
    _waitingType = response;
    _waitingMessageId = messageId;
    _socket!.add(
      jsonEncode({
        'protocol_version': 2,
        'type': type,
        'message_id': messageId,
        'session_id': payload.remove('session_id'),
        'participant_id': payload.remove('participant_id'),
        'sequence': payload.remove('sequence'),
        'payload': payload,
      }),
    );
    try {
      return await completer.future.timeout(const Duration(seconds: 8));
    } finally {
      if (identical(_waiting, completer)) {
        _waiting = null;
        _waitingType = null;
        _waitingMessageId = null;
      }
    }
  }

  void _receive(WebSocket socket, dynamic raw) {
    if (!identical(socket, _socket)) {
      _diag('message_ignored', {'reason': 'old_socket'});
      return;
    }
    try {
      final data = jsonDecode(raw as String) as Map<String, dynamic>;
      if (data['protocol_version'] != 2) return;
      if (data['type'] == 'JOIN_REJECTED') {
        final reason =
            (data['payload'] as Map?)?['reason'] as String? ?? 'Join rejected';
        if (_waiting != null && !_waiting!.isCompleted) {
          _waiting!.completeError(StateError(reason));
        } else {
          error = reason;
          state = 'rejected';
          notifyListeners();
        }
        return;
      }
      if (data['type'] == 'SESSION_ENDED' &&
          data['session_id'] == credential?.sessionId) {
        unawaited(_sessionEnded());
        return;
      }
      if (matchesSavedSessionExpiration(credential, data)) {
        // The saved TV certificate was pinned before this socket was opened.
        final expiring = _sessionExpired();
        _expirationOperation = expiring;
        unawaited(
          expiring.whenComplete(() {
            if (identical(_expirationOperation, expiring)) {
              _expirationOperation = null;
            }
          }),
        );
        return;
      }
      if (matchesSavedMemberRevocation(credential, data)) {
        unawaited(_memberRevoked());
        return;
      }
      final requestId = (data['payload'] as Map?)?['request_message_id'];
      if (data['type'] == _waitingType &&
          requestId == _waitingMessageId &&
          _waiting != null &&
          !_waiting!.isCompleted) {
        _waiting!.complete(data);
      }
      if (data['type'] == 'INVITATION_OFFER') {
        final pending = _pendingInvitation;
        if (pending != null &&
            !pending.result.isCompleted &&
            requestId == pending.id &&
            data['session_id'] == credential?.sessionId &&
            data['participant_id'] == credential?.participantId) {
          final payload = data['payload'];
          if (payload is Map<String, dynamic>) pending.result.complete(payload);
        }
        return;
      }
      if (data['type'] == 'COMMAND_ACK' &&
          data['session_id'] == credential?.sessionId &&
          data['participant_id'] == credential?.participantId &&
          requestId is String) {
        final ackPayload = data['payload'] as Map?;
        _diag('command_ack', {
          'request': requestId,
          'accepted': ackPayload?['accepted'],
          'reason': _safeReason(ackPayload?['reason']),
          'tv_playback_rev': ackPayload?['playback_revision'],
          'local_playback_rev': playback.revision,
          'playback_id': playback.playbackId,
          'state': playback.status,
          'queue_rev': queueRevision,
          'last_tv_event_seq': projection.lastTvSequence,
          'pending': _pendingCommands.containsKey(requestId),
        });
        final pending = _pendingCommands.remove(requestId);
        if (pending != null && !pending.isCompleted) {
          try {
            pending.complete(SharedCommandResult.fromAck(data));
          } catch (e) {
            pending.completeError(e);
          }
        }
      }
      if (data['type'] == 'JOIN_ACCEPTED' || data['type'] == 'AUTH_ACCEPTED') {
        final receivedMode = (data['payload'] as Map?)?['mode'];
        if (receivedMode is String) projection.mode = receivedMode;
      }
      if (data['type'] == 'SESSION_SNAPSHOT' ||
          data['type'] == 'SESSION_UPDATE' ||
          data['type'] == 'QUEUE_UPDATED' ||
          data['type'] == 'PLAYBACK_STATE' ||
          data['type'] == 'HISTORY_SNAPSHOT' ||
          data['type'] == 'HISTORY_ADDED') {
        if (credential == null || data['session_id'] != credential!.sessionId) {
          return;
        }
      }
      if (data['type'] == 'HISTORY_SNAPSHOT' ||
          data['type'] == 'HISTORY_ADDED') {
        _applyHistoryMessage(data);
      } else if (data['type'] == 'SESSION_SNAPSHOT') {
        // A delayed reply to an earlier request must not replace a newer TV
        // broadcast or the current connection's requested snapshot.
        final pending = requestId is String
            ? _pendingSnapshots.remove(requestId)
            : null;
        final payload = data['payload'] as Map?;
        final before = playback.revision;
        if (pending == null) {
          _diag('snapshot_ignored', {
            'request': requestId,
            'reason': 'uncorrelated',
            'tv_playback_rev': payload?['playback_revision'],
            'tv_queue_rev': payload?['queue_revision'],
            'local_playback_rev': before,
            'event_seq': data['sequence'],
          });
          return;
        }
        if (!projection.acceptTvSequence(data['sequence'] as int?)) {
          _diag('snapshot_ignored', {
            'request': requestId,
            'reason': 'old_event_sequence',
            'tv_playback_rev': payload?['playback_revision'],
            'tv_queue_rev': payload?['queue_revision'],
            'local_playback_rev': before,
            'event_seq': data['sequence'],
          });
          if (!pending.isCompleted) pending.complete(false);
          return;
        }
        onlineParticipants =
            ((data['payload'] as Map?)?['participants'] as List?)?.length ?? 0;
        projection.applySnapshot(data['payload'] as Map<String, dynamic>);
        _diag('snapshot_applied', {
          'request': requestId,
          'tv_playback_rev': payload?['playback_revision'],
          'tv_queue_rev': payload?['queue_revision'],
          'before_playback_rev': before,
          'local_playback_rev': playback.revision,
          'event_seq': data['sequence'],
          'authoritative': true,
        });
        _hasSnapshot = true;
        error = null;
        if (!pending.isCompleted) pending.complete(true);
        notifyListeners();
      } else if (data['type'] == 'SESSION_UPDATE') {
        if (state != 'joined' || !_hasSnapshot) return;
        final payload = data['payload'];
        if (payload is! Map<String, dynamic> ||
            !projection.applySessionUpdate(data['sequence'] as int?, payload)) {
          _diag('authority_event_ignored', {
            'reason': 'invalid_or_stale',
            'event_seq': data['sequence'],
            'last_tv_event_seq': projection.lastTvSequence,
          });
          return;
        }
        _diag('authority_event_applied', {
          'mode': mode,
          'event_seq': data['sequence'],
          'queue_rev': queueRevision,
          'playback_rev': playback.revision,
        });
        notifyListeners();
      } else if (data['type'] == 'QUEUE_UPDATED') {
        if (!projection.acceptTvSequence(data['sequence'] as int?)) return;
        projection.applyQueue(data['payload'] as Map<String, dynamic>);
        notifyListeners();
      } else if (data['type'] == 'PLAYBACK_STATE') {
        final payload = data['payload'] as Map<String, dynamic>;
        final before = playback.revision;
        final beforeStatus = playback.status;
        if (!projection.acceptTvSequence(data['sequence'] as int?)) {
          _diag('playback_event_ignored', {
            'reason': 'old_event_sequence',
            'tv_playback_rev': payload['playback_revision'],
            'local_playback_rev': before,
            'event_seq': data['sequence'],
          });
          return;
        }
        projection.applyQueue(data['payload'] as Map<String, dynamic>);
        projection.applyPlayback(data['payload'] as Map<String, dynamic>);
        if (playback.revision != before || playback.status != beforeStatus) {
          _diag('playback_event_applied', {
            'tv_playback_rev': payload['playback_revision'],
            'tv_queue_rev': payload['queue_revision'],
            'before_playback_rev': before,
            'local_playback_rev': playback.revision,
            'event_seq': data['sequence'],
            'state': playback.status,
          });
        }
        notifyListeners();
      } else if (data['type'] == 'PARTICIPANT_CONNECTED' ||
          data['type'] == 'PARTICIPANT_DISCONNECTED' ||
          data['type'] == 'PARTICIPANT_LEFT' ||
          data['type'] == 'PARTICIPANT_REVOKED') {
        _send('SNAPSHOT_REQUEST', {
          'session_id': credential?.sessionId,
          'participant_id': credential?.participantId,
          'sequence': _nextSequence(),
        });
      }
    } catch (_) {
      error = 'Invalid TV session response';
      notifyListeners();
    }
  }

  void _applyHistoryMessage(Map<String, dynamic> data) {
    if (state != 'joined' ||
        credential == null ||
        data['participant_id'] != null &&
            data['participant_id'] != credential!.participantId) {
      return;
    }
    final sequence = data['sequence'];
    final payload = data['payload'];
    if (sequence is! int ||
        sequence <= _historyLastSequence ||
        payload is! Map<String, dynamic>) {
      return;
    }
    final revision = payload['history_revision'];
    if (revision is! int || revision < 0) return;
    final session = credential!.sessionId;
    if (data['type'] == 'HISTORY_SNAPSHOT') {
      if (payload['available'] != true) {
        _historySynchronized = false;
        notifyListeners();
        return;
      }
      final raw = payload['entries'];
      if (raw is! List || raw.length > 50) return;
      final parsed = raw
          .map(
            (entry) =>
                SharedPlayedSong.parse(Map<String, dynamic>.from(entry as Map)),
          )
          .toList();
      if (parsed.map((song) => song.playbackId).toSet().length !=
          parsed.length) {
        return;
      }
      _history = List.unmodifiable(parsed);
      _historyRevision = revision;
      _historyLastSequence = sequence;
      _historySessionId = session;
      _historySynchronized = true;
      notifyListeners();
      return;
    }
    if (revision != _historyRevision + 1 ||
        _historySessionId != session ||
        !_historySynchronized) {
      requestHistory();
      return;
    }
    final entry = payload['entry'];
    if (entry is! Map) return;
    final played = SharedPlayedSong.parse(Map<String, dynamic>.from(entry));
    if (_history.any((song) => song.playbackId == played.playbackId)) return;
    _history = List.unmodifiable([played, ..._history].take(50));
    _historyRevision = revision;
    _historyLastSequence = sequence;
    notifyListeners();
  }

  void requestHistory() {
    final saved = credential;
    if (saved == null || state != 'joined') {
      return;
    }
    _send('HISTORY_REQUEST', {
      'session_id': saved.sessionId,
      'participant_id': saved.participantId,
      'sequence': _nextSequence(),
    });
  }

  /// Offline cache is display-only and never replaces a synchronized TV snapshot.
  void showCachedHistory(
    String tvId,
    String sessionId,
    List<SharedPlayedSong> songs,
  ) {
    if (_historySynchronized ||
        credential?.tvId != tvId ||
        credential?.sessionId != sessionId ||
        _historySessionId == sessionId && _history.isNotEmpty) {
      return;
    }
    _history = List.unmodifiable(songs.take(50));
    _historySessionId = sessionId;
    notifyListeners();
  }

  Future<void> _join(
    Uri endpoint,
    String? expectedTvId,
    String? expectedSessionId,
    String method,
    String invitationId,
    String secretText,
    String certSha256,
    String participantPin,
  ) async {
    final epoch = _pairingEpoch;
    state = 'joining';
    error = null;
    notifyListeners();
    try {
      await _connect(endpoint, certSha256);
      final clientNonce = _b64(_randomBytes(24));
      final challenge = await _request('JOIN_SESSION', {
        'session_id': expectedSessionId,
        'method': method,
        'invitation_id': invitationId,
        'client_nonce': clientNonce,
      }, 'JOIN_CHALLENGE');
      final tvId = (challenge['payload'] as Map)['tv_id'] as String;
      final session = challenge['session_id'] as String;
      final serverNonce =
          (challenge['payload'] as Map)['server_nonce'] as String;
      if ((expectedTvId != null && expectedTvId != tvId) ||
          (expectedSessionId != null && expectedSessionId != session)) {
        throw StateError('TV identity did not match the invitation');
      }
      final secret = method == 'qr'
          ? base64Url.decode(base64Url.normalize(secretText))
          : utf8.encode(secretText);
      final transcript =
          'koke-v2-join|$tvId|$session|$method|$invitationId|$clientNonce|$serverNonce';
      final serverProof =
          (challenge['payload'] as Map)['server_proof'] as String? ?? '';
      if (serverProof != _mac(secret, '$transcript|server')) {
        throw StateError('TV could not prove the displayed invitation');
      }
      final accepted = await _request('JOIN_PROOF', {
        'session_id': session,
        'proof': _mac(secret, '$transcript|client'),
        'pin': participantPin,
      }, 'JOIN_ACCEPTED');
      final sealed =
          (accepted['payload'] as Map)['sealed_credential'] as String;
      final plain = await platform.decryptJoin(
        _b64(secret),
        transcript,
        sealed,
      );
      final member = jsonDecode(plain) as Map<String, dynamic>;
      if (member['tv_id'] != tvId ||
          member['session_id'] != session ||
          member['participant_id'] != accepted['participant_id']) {
        throw StateError('Issued credential identity mismatch');
      }
      final stored = SharedCredential.parse({
        ...member,
        'version': 2,
        'endpoint': endpoint.toString(),
        'cert_sha256': certSha256,
      });
      await _writeCredential(stored, epoch);
      if (epoch != _pairingEpoch) throw StateError('Pairing changed');
      credential = stored;
      projection.reset();
      _hasSnapshot = false;
      _joined();
    } catch (e) {
      _socket?.close();
      if (epoch == _pairingEpoch) {
        state = 'join failed';
        error = e.toString();
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> _sessionEnded() async {
    _pairingEpoch++;
    _failPending('TV shared session ended');
    final socket = _socket;
    _socket = null;
    _retry?.cancel();
    _heartbeat?.cancel();
    _httpClient?.close(force: true);
    _httpClient = null;
    state = 'session ended';
    onlineParticipants = 0;
    projection.reset();
    _hasSnapshot = false;
    notifyListeners();
    await socket?.close();
  }

  Future<void> _sessionExpired() async {
    if (credential == null) return;
    _pairingEpoch++;
    if (_waiting != null && !_waiting!.isCompleted) {
      _waiting!.completeError(StateError('TV session expired'));
    }
    _failPending('TV session expired');
    _retry?.cancel();
    _retry = null;
    _heartbeat?.cancel();
    final socket = _socket;
    _socket = null;
    _httpClient?.close(force: true);
    _httpClient = null;
    try {
      await _deleteCredential();
      credential = null;
      _storedPairingUnreadable = false;
      joinNotice =
          'The TV session expired after 24 hours. Scan its new QR code.';
      state = 'not joined';
      error = null;
      onlineParticipants = 0;
      projection.reset();
      _hasSnapshot = false;
      _lastUserActivitySignal = null;
      notifyListeners();
    } catch (_) {
      // A failed secure-store delete cannot silently release the pairing lock.
      state = 'pairing recovery required';
      error = 'TV session expired, but saved pairing could not be removed.';
      notifyListeners();
    } finally {
      await socket?.close();
    }
  }

  Future<void> _memberRevoked() async {
    if (credential == null) return;
    _pairingEpoch++;
    if (_waiting != null && !_waiting!.isCompleted) {
      _waiting!.completeError(StateError('TV revoked this phone'));
    }
    _failPending('TV revoked this phone');
    _retry?.cancel();
    _retry = null;
    _heartbeat?.cancel();
    final socket = _socket;
    _socket = null;
    _httpClient?.close(force: true);
    _httpClient = null;
    try {
      await _deleteCredential();
      credential = null;
      _storedPairingUnreadable = false;
      joinNotice =
          'This phone was removed from the TV. Scan its QR to join again.';
      state = 'not joined';
      error = null;
      onlineParticipants = 0;
      projection.reset();
      _hasSnapshot = false;
      _lastUserActivitySignal = null;
      notifyListeners();
    } catch (_) {
      state = 'pairing recovery required';
      error = 'TV removed this phone, but saved pairing could not be removed.';
      notifyListeners();
    } finally {
      await socket?.close();
    }
  }

  Future<void> _resume() {
    if (_resumeOperation case final running?) return running;
    final running = _resumeInternal();
    _resumeOperation = running;
    running.then(
      (_) {
        if (identical(_resumeOperation, running)) _resumeOperation = null;
      },
      onError: (Object _, StackTrace _) {
        if (identical(_resumeOperation, running)) _resumeOperation = null;
      },
    );
    return running;
  }

  Future<void> _resumeInternal() async {
    final saved = credential;
    final epoch = _pairingEpoch;
    bool stillCurrent() =>
        identical(credential, saved) && epoch == _pairingEpoch;
    if (saved == null || _closed || _resuming) return;
    if (saved.endpoint.scheme != 'wss' ||
        !V2CertificatePin.valid(saved.certSha256)) {
      state = 'secure re-pair required';
      error = 'Scan a new secure TV QR to replace the old V2 connection.';
      notifyListeners();
      return;
    }
    _resuming = true;
    // Never present an old TV session view as current during reauthentication.
    projection.reset();
    _hasSnapshot = false;
    state = 'reconnecting';
    error = null;
    notifyListeners();
    try {
      var connectedEndpoint = saved.endpoint;
      try {
        await _connect(connectedEndpoint, saved.certSha256);
      } catch (originalError) {
        if (originalError is StateError &&
            originalError.toString().contains('TV certificate changed')) {
          rethrow;
        }
        var recovered = false;
        if (saved.endpoint.host != '10.0.2.2') {
          final discovered = await platform.discover().timeout(
            const Duration(seconds: 7),
          );
          for (final candidate in [
            ...matchingRecoveryEndpoints(saved, discovered),
            ...matchingExpirationCheckEndpoints(saved, discovered),
          ]) {
            if (!stillCurrent()) return;
            try {
              await _connect(candidate, saved.certSha256);
              connectedEndpoint = candidate;
              recovered = true;
              break;
            } catch (candidateError) {
              if (candidateError is StateError &&
                  candidateError.toString().contains(
                    'TV certificate changed',
                  )) {
                rethrow;
              }
            }
          }
        }
        if (!recovered) rethrow;
      }
      if (!stillCurrent()) {
        _socket?.close();
        return;
      }
      final challenge = await _request('AUTH_RESUME', {
        'session_id': saved.sessionId,
        'participant_id': saved.participantId,
      }, 'AUTH_CHALLENGE');
      if ((challenge['payload'] as Map)['tv_id'] != saved.tvId ||
          challenge['session_id'] != saved.sessionId) {
        throw StateError('Saved TV identity mismatch');
      }
      final nonce = (challenge['payload'] as Map)['nonce'] as String;
      final secret = base64Url.decode(base64Url.normalize(saved.secret));
      final proof = _mac(
        secret,
        'koke-v2-resume|${saved.tvId}|${saved.sessionId}|${saved.participantId}|$nonce',
      );
      await _request('AUTH_PROOF', {
        'session_id': saved.sessionId,
        'participant_id': saved.participantId,
        'proof': proof,
      }, 'AUTH_ACCEPTED');
      if (!stillCurrent()) return;
      if (connectedEndpoint != saved.endpoint) {
        final updated = SharedCredential(
          saved.tvId,
          saved.sessionId,
          saved.participantId,
          saved.secret,
          connectedEndpoint,
          saved.expiresAt,
          saved.certSha256,
        );
        await _writeCredential(updated, epoch);
        if (!stillCurrent()) return;
        credential = updated;
      }
      if (!stillCurrent()) return;
      _joined();
    } catch (e) {
      if (!stillCurrent()) return;
      if (e.toString().contains('TV certificate changed')) {
        state = 'secure re-pair required';
        error = 'TV certificate changed; scan a new secure QR.';
        notifyListeners();
      } else if (e.toString().contains('invalid_credentials') ||
          e.toString().contains('unauthorized')) {
        state = 'rejected';
        error = 'Saved TV pairing was rejected. Unpair before joining another session.';
        notifyListeners();
      } else {
        state = 'not joined';
        error = 'Unable to reach your TV. Check the connection and try again.';
        notifyListeners();
        _scheduleRetry();
      }
    } finally {
      _resuming = false;
      if (!_closed) notifyListeners();
    }
  }

  void _joined() {
    _attempt = 0;
    _retry?.cancel();
    state = 'joined';
    _hasSnapshot = false;
    if (_historySessionId != credential?.sessionId) _history = const [];
    _historySessionId = credential?.sessionId;
    _historySynchronized = false;
    _historyLastSequence = -1;
    error = null;
    _lastUserActivitySignal = null;
    _diag('authenticated', {
      'local_playback_rev': playback.revision,
      'playback_id': playback.playbackId,
      'state': playback.status,
      'queue_rev': queueRevision,
      'last_tv_event_seq': projection.lastTvSequence,
    });
    notifyListeners();
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_socket?.readyState == WebSocket.open) {
        _send('HEARTBEAT', {
          'session_id': credential?.sessionId,
          'participant_id': credential?.participantId,
          'sequence': _nextSequence(),
        });
      }
    });
    unawaited(
      _refreshSnapshot().then((_) => requestHistory()).catchError((Object _) {
        _hasSnapshot = false;
        error = 'TV snapshot unavailable; reconnect to refresh shared controls';
        notifyListeners();
      }),
    );
  }

  int _nextSequence() {
    final current = DateTime.now().microsecondsSinceEpoch;
    _sequence = max(_sequence + 1, current);
    return _sequence;
  }

  /// Coalesced, authenticated UI activity; the TV supplies the timestamp.
  void markUserActivity() {
    final saved = credential;
    if (state != 'joined' ||
        saved == null ||
        _socket?.readyState != WebSocket.open) {
      return;
    }
    final now = DateTime.now();
    final last = _lastUserActivitySignal;
    if (last != null && now.difference(last) < const Duration(seconds: 30)) {
      return;
    }
    _lastUserActivitySignal = now;
    _send('USER_ACTIVITY', {
      'session_id': saved.sessionId,
      'participant_id': saved.participantId,
      'sequence': _nextSequence(),
    });
  }

  void _send(String type, Map<String, dynamic> fields) {
    final socket = _socket;
    if (socket?.readyState != WebSocket.open) return;
    socket!.add(
      jsonEncode({
        'protocol_version': 2,
        'type': type,
        'message_id': _b64(_randomBytes(16)),
        'session_id': fields['session_id'],
        'participant_id': fields['participant_id'],
        'sequence': fields['sequence'],
        'payload': <String, dynamic>{},
      }),
    );
  }

  Future<SingerInvitation> requestSingerInvitation() async {
    final saved = credential;
    final socket = _socket;
    if (!canInvite ||
        saved == null ||
        socket == null ||
        socket.readyState != WebSocket.open ||
        _pendingInvitation != null) {
      throw StateError('Invitation unavailable');
    }
    final id = _b64(_randomBytes(16));
    final result = Completer<Map<String, dynamic>>();
    final generation = _connectionGeneration;
    _pendingInvitation = (id: id, result: result);
    try {
      socket.add(
        jsonEncode({
          'protocol_version': 2,
          'type': 'INVITATION_REQUEST',
          'message_id': id,
          'session_id': saved.sessionId,
          'participant_id': saved.participantId,
          'sequence': _nextSequence(),
          'payload': <String, dynamic>{},
        }),
      );
      final offer = await result.future.timeout(const Duration(seconds: 8));
      if (!canInvite ||
          !identical(socket, _socket) ||
          offer['accepted'] != true ||
          offer['invitation'] is! Map<String, dynamic> ||
          offer['pin'] is! String) {
        throw StateError('Invitation unavailable');
      }
      final qr = jsonEncode(offer['invitation']);
      final pin = offer['pin'] as String;
      final parsed = SharedInvitation.parse(qr);
      if (parsed.tvId != saved.tvId ||
          parsed.sessionId != saved.sessionId ||
          parsed.certSha256 != saved.certSha256 ||
          !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
        throw const FormatException('Invalid TV invitation');
      }
      return SingerInvitation(qr, pin, parsed.expiresAt, generation);
    } finally {
      if (_pendingInvitation?.id == id) _pendingInvitation = null;
    }
  }

  void _failPending(String reason) {
    final invitation = _pendingInvitation;
    _pendingInvitation = null;
    if (invitation != null && !invitation.result.isCompleted) {
      invitation.result.completeError(StateError(reason));
    }
    for (final pending in _pendingCommands.values) {
      if (!pending.isCompleted) pending.completeError(StateError(reason));
    }
    _pendingCommands.clear();
    for (final pending in _pendingSnapshots.values) {
      if (!pending.isCompleted) pending.completeError(StateError(reason));
    }
    _pendingSnapshots.clear();
  }

  Future<void> _refreshSnapshot() async {
    final saved = credential;
    final socket = _socket;
    if (saved == null ||
        state != 'joined' ||
        socket?.readyState != WebSocket.open) {
      throw StateError('TV session disconnected');
    }
    // A newer broadcast can overtake an older snapshot reply. Retry once so
    // controls open only after a complete, current authoritative snapshot.
    for (var attempt = 0; attempt < 2; attempt++) {
      final id = _b64(_randomBytes(16));
      final pending = Completer<bool>();
      _pendingSnapshots[id] = pending;
      _diag('snapshot_requested', {
        'request': id,
        'attempt': attempt + 1,
        'local_playback_rev': playback.revision,
        'queue_rev': queueRevision,
      });
      socket!.add(
        jsonEncode({
          'protocol_version': 2,
          'type': 'SNAPSHOT_REQUEST',
          'message_id': id,
          'session_id': saved.sessionId,
          'participant_id': saved.participantId,
          'sequence': _nextSequence(),
          'payload': <String, dynamic>{},
        }),
      );
      try {
        if (await pending.future.timeout(const Duration(seconds: 8))) return;
      } finally {
        _pendingSnapshots.remove(id);
      }
    }
    throw StateError('TV snapshot was superseded by newer playback state');
  }

  Future<SharedCommandResult> _command(
    String type,
    Map<String, dynamic> payload,
  ) {
    final result = _mutationTail.then((_) => _executeCommand(type, payload));
    _mutationTail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }

  Future<SharedCommandResult> _executeCommand(
    String type,
    Map<String, dynamic> payload,
  ) async {
    final saved = credential;
    final socket = _socket;
    if (saved == null ||
        state != 'joined' ||
        socket?.readyState != WebSocket.open) {
      return const SharedCommandResult(false, 'TV session disconnected');
    }
    final profileUpdate = type == 'PROFILE_UPDATE';
    if (!canWrite && !(profileUpdate && hasAuthoritativeSnapshot)) {
      return const SharedCommandResult(
        false,
        'TV shared controls are read-only',
      );
    }
    final id = _b64(_randomBytes(16));
    final pending = Completer<SharedCommandResult>();
    _pendingCommands[id] = pending;
    final revision = profileUpdate
        ? 0
        : SharedV2Command.queueTypes.contains(type)
        ? queueRevision
        : playback.revision;
    _diag('command_sent', {
      'request': id,
      'type': type,
      'expected_playback_rev': SharedV2Command.playbackTypes.contains(type)
          ? revision
          : null,
      'local_playback_rev': playback.revision,
      'queue_rev': queueRevision,
      'expected_queue_rev': SharedV2Command.queueTypes.contains(type)
          ? revision
          : null,
      'playback_id': playback.playbackId,
      'state': playback.status,
      'last_tv_event_seq': projection.lastTvSequence,
    });
    socket!.add(
      jsonEncode(
        profileUpdate
            ? <String, dynamic>{
                'protocol_version': 2,
                'type': type,
                'message_id': id,
                'session_id': saved.sessionId,
                'participant_id': saved.participantId,
                'sequence': _nextSequence(),
                'revision': 0,
                'payload': payload,
              }
            : SharedV2Command.encode(
                type: type,
                commandId: id,
                sessionId: saved.sessionId,
                participantId: saved.participantId,
                sequence: _nextSequence(),
                revision: revision,
                payload: payload,
              ),
      ),
    );
    SharedCommandResult result;
    try {
      result = await pending.future.timeout(const Duration(seconds: 8));
    } catch (_) {
      _hasSnapshot = false;
      error = 'TV command result unknown; reconnect to refresh before retrying';
      notifyListeners();
      rethrow;
    } finally {
      _pendingCommands.remove(id);
    }
    // Acknowledgment is not a queue snapshot. Wait for the TV's authoritative view.
    try {
      await _refreshSnapshot();
    } catch (_) {
      _hasSnapshot = false;
      error =
          'TV snapshot unavailable; reconnect before sending another command';
      notifyListeners();
      return result;
    }
    _diag('command_snapshot_complete', {
      'request': id,
      'type': type,
      'accepted': result.accepted,
      'reason': _safeReason(result.reason),
      'local_playback_rev': playback.revision,
      'queue_rev': queueRevision,
    });
    error = result.accepted ? null : result.reason;
    notifyListeners();
    return result;
  }

  Future<SharedCommandResult> addVideo(
    String videoId,
    String title,
    String channel,
  ) {
    if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
      throw const FormatException('Invalid YouTube video ID');
    }
    if (title.trim().isEmpty ||
        title.length > 160 ||
        channel.trim().isEmpty ||
        channel.length > 120) {
      throw const FormatException('Invalid karaoke video metadata');
    }
    return _command('QUEUE_ADD', {
      'video_id': videoId,
      'title': title,
      'channel': channel,
    });
  }

  Future<SharedCommandResult> updateNickname(String nickname) {
    final cleaned = nickname.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty ||
        cleaned.length > 20 ||
        cleaned.runes.any((code) => code < 32 || code == 127)) {
      throw const FormatException('Enter a nickname of up to 20 characters');
    }
    return _command('PROFILE_UPDATE', {'nickname': cleaned});
  }

  Future<SharedCommandResult> removeUpcoming(String entryId) =>
      _command('QUEUE_REMOVE', {'queue_entry_id': entryId});
  Future<SharedCommandResult> reorderUpcoming(List<String> entryIds) =>
      _command('QUEUE_REORDER', {'queue_entry_ids': entryIds});
  Future<SharedCommandResult> clearUpcoming() =>
      _command('QUEUE_CLEAR', <String, dynamic>{});

  Map<String, dynamic> _targetPayload([int? deltaMs]) {
    final payload = <String, dynamic>{};
    if (playback.playbackId case final id?) payload['target_playback_id'] = id;
    if (deltaMs != null) payload['delta_ms'] = deltaMs;
    return payload;
  }

  Future<SharedCommandResult> play() => _command('PLAY', _targetPayload());
  Future<SharedCommandResult> pause() => _command('PAUSE', _targetPayload());
  Future<SharedCommandResult> seek(int deltaMs) =>
      _command('SEEK', _targetPayload(deltaMs));
  Future<SharedCommandResult> replay() => _command('REPLAY', _targetPayload());
  Future<SharedCommandResult> next() => _command('NEXT', _targetPayload());
  Future<SharedCommandResult> stop() => _command('STOP', _targetPayload());

  void _lost(WebSocket socket) {
    if (!identical(socket, _socket) || _closed) return;
    _socket = null;
    _hasSnapshot = false;
    _historySynchronized = false;
    _httpClient?.close(force: true);
    _httpClient = null;
    _heartbeat?.cancel();
    if (_waiting != null && !_waiting!.isCompleted) {
      _waiting!.completeError(StateError('TV connection closed'));
    }
    _failPending('TV connection closed');
    if (credential != null) {
      state = 'reconnecting';
      error = null;
      _scheduleRetry();
    } else {
      state = 'not joined';
    }
    notifyListeners();
  }

  void _scheduleRetry() {
    if (!canRetrySavedPairing || _retry != null) {
      return;
    }
    final delay = v2ReconnectDelay(
      _attempt,
      jitterMilliseconds: Random.secure().nextInt(1000),
    );
    _attempt = min(_attempt + 1, 5);
    _retry = Timer(delay, () {
      _retry = null;
      unawaited(_resume());
    });
  }

  Future<void> retry() {
    if (!canRetrySavedPairing || _resuming) return Future<void>.value();
    _retry?.cancel();
    _retry = null;
    return _resume();
  }

  /// Removes this phone's saved pairing when the TV cannot acknowledge LEAVE.
  /// The TV's participant record remains until its owner revokes it or the
  /// shared session ends. Connected phones must use the acknowledged leave().
  Future<void> forgetSavedPairingLocally() async {
    if (state == 'joined') throw StateError('Leave the active session first');
    if (!hasSavedPairing) return;
    if (_unpairing) throw StateError('Unpair is in progress');
    _unpairing = true;
    try {
      final saved = credential;
      _pairingEpoch++;
      credential = null;
      try {
        await _deleteCredential();
      } catch (_) {
        credential = saved;
        rethrow;
      }
      _storedPairingUnreadable = false;
      joinNotice = null;
      _retry?.cancel();
      _retry = null;
      _heartbeat?.cancel();
      if (_waiting != null && !_waiting!.isCompleted) {
        _waiting!.completeError(StateError('Pairing removed'));
      }
      _failPending('Pairing removed');
      _socket?.close();
      _socket = null;
      _httpClient?.close(force: true);
      _httpClient = null;
      _attempt = 0;
      state = 'not joined';
      error = null;
      onlineParticipants = 0;
      projection.reset();
      _hasSnapshot = false;
      notifyListeners();
    } finally {
      _unpairing = false;
    }
  }

  Future<void> leave() async {
    final saved = credential;
    if (saved == null || state != 'joined') {
      throw StateError('Connect before leaving');
    }
    final ack = await _request('LEAVE_SESSION', {
      'session_id': saved.sessionId,
      'participant_id': saved.participantId,
      'sequence': _nextSequence(),
    }, 'COMMAND_ACK');
    if ((ack['payload'] as Map)['accepted'] != true) {
      throw StateError('Leave not acknowledged');
    }
    _pairingEpoch++;
    await _deleteCredential();
    _failPending('Left shared session');
    credential = null;
    joinNotice = null;
    _heartbeat?.cancel();
    _retry?.cancel();
    _socket?.close();
    _socket = null;
    _httpClient?.close(force: true);
    _httpClient = null;
    state = 'not joined';
    onlineParticipants = 0;
    projection.reset();
    _hasSnapshot = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _failPending('Shared connection disposed');
    _heartbeat?.cancel();
    _retry?.cancel();
    _socket?.close();
    _httpClient?.close(force: true);
    super.dispose();
  }
}
