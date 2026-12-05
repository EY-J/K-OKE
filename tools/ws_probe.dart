import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Development-only negative pairing probe. Never prints tokens or session keys.
Future<void> main(List<String> args) async {
  final offer = args.isEmpty
      ? null
      : jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(args.first))))
          as Map<String, dynamic>;
  final socket = await WebSocket.connect('ws://127.0.0.1:18765')
      .timeout(const Duration(seconds: 5));
  try {
    socket.add(jsonEncode({
      'protocol_version': 1,
      'type': 'pair.request',
      'tv_id': offer?['tv_id'] ?? 'invalid',
      'nonce': offer?['nonce'] ?? 'invalid',
    }));
    final response = jsonDecode(await socket.first.timeout(const Duration(seconds: 5)) as String)
        as Map<String, dynamic>;
    if (response['type'] != 'pair.reject' ||
        response['reason'] != 'invalid_or_expired_offer') {
      throw StateError('Invalid pairing attempt was not rejected');
    }
    stdout.writeln(offer == null
        ? 'PASS: invalid pairing rejected'
        : 'PASS: expired or stale pairing offer rejected');
  } finally {
    await socket.close();
  }
}
