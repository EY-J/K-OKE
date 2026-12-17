import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Receives the private QR through stdin; never prints its token or certificate pin.
Future<void> main() async {
  final qr = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map<String, dynamic>;
  final advertised = Uri.tryParse(qr['endpoint'] as String? ?? '');
  if (qr['protocol_version'] != 2 || qr['type'] != 'session.invitation' ||
      advertised == null || advertised.scheme != 'wss' ||
      advertised.host.isEmpty || advertised.port == 0 ||
      qr['cert_sha256'] is! String) {
    throw StateError('Invalid secure TV emulator invitation');
  }
  final endpoint = advertised.host == '10.0.2.2'
      ? Uri.parse('wss://127.0.0.1:18766')
      : advertised;
  final pin = qr['cert_sha256'] as String;
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false));
  var pinVerified = false;
  client.badCertificateCallback = (cert, host, port) {
    final digest = base64Url.encode(sha256.convert(cert.der).bytes).replaceAll('=', '');
    final now = DateTime.now().toUtc();
    pinVerified = host == endpoint.host && port == endpoint.port && digest == pin &&
        !now.isBefore(cert.startValidity.toUtc()) && !now.isAfter(cert.endValidity.toUtc());
    return pinVerified;
  };
  try {
    // The ADB forward or LAN relay is transport only; the QR pin is the TV identity.
    final socket = await WebSocket.connect(endpoint.toString(),
        customClient: client).timeout(const Duration(seconds: 8));
    try {
      if (!pinVerified) throw StateError('TV certificate pin was not verified');
      stdout.writeln('PASS: TV QR certificate pin, TLS, and WSS upgrade verified.');
    } finally {
      await socket.close();
    }
  } finally {
    client.close(force: true);
  }
}
