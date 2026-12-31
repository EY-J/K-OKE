import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_ui_tokens.dart';
import 'package:koke_mobile/qr_scanner_page.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

String invitation({int? expiry, String invitationId = 'i'}) => jsonEncode({
  'protocol_version': 2,
  'type': 'session.invitation',
  'pin_required': true,
  'tv_id': 'fixture-tv',
  'session_id': 's' * 32,
  'invitation_id': invitationId * 24,
  'endpoint': 'wss://192.0.2.1:8766',
  'cert_sha256': base64Url.encode(List<int>.filled(32, 9)).replaceAll('=', ''),
  'token': base64Url.encode(List<int>.filled(32, 7)).replaceAll('=', ''),
  'expires_at_ms':
      expiry ??
      DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
});

BarcodeCapture qrCodes(Iterable<String> values) => BarcodeCapture(
  barcodes: [
    for (final value in values)
      Barcode(format: BarcodeFormat.qrCode, rawValue: value),
  ],
);

void main() {
  setUpAll(() async {
    final loader = FontLoader(KokeType.fontFamily);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Kanit-$weight.ttf'));
    }
    await loader.load();
  });

  Widget page({
    ThemeData? theme,
    Widget Function(ValueChanged<String>)? previewBuilder,
    Future<String?> Function()? pickImagePath,
    Future<BarcodeCapture?> Function(String)? analyzeImage,
  }) => MaterialApp(
    theme: theme,
    home: KokeQrScannerPage(
      previewBuilder:
          previewBuilder ?? (_) => const ColoredBox(color: Color(0xFF30445D)),
      pickImagePath: pickImagePath,
      analyzeImage: analyzeImage,
    ),
  );

  testWidgets('scanner shows branded instructions over a live preview slot', (
    tester,
  ) async {
    await tester.pumpWidget(page());

    expect(find.text('Scan TV QR'), findsOneWidget);
    expect(find.text('Center the TV QR'), findsOneWidget);
    expect(find.byKey(const Key('scanner_viewfinder')), findsOneWidget);
    expect(find.byKey(const Key('scanner_guidance_card')), findsOneWidget);
    expect(find.textContaining('Shared PIN'), findsOneWidget);
    expect(find.text('Upload QR Code'), findsOneWidget);

    expect(find.byType(ColoredBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'scanner text stays legible over the dark preview in Light Mode',
    (tester) async {
      await tester.pumpWidget(page(theme: KokeThemes.light));
      for (final label in [
        'Scan TV QR',
        'Center the TV QR',
        'Next, enter the Shared PIN.',
      ]) {
        expect(
          tester.widget<Text>(find.text(label)).style?.color,
          KokeColors.dark.text,
        );
      }
    },
  );

  for (final size in [
    const Size(320, 480),
    const Size(390, 844),
    const Size(640, 360),
  ]) {
    testWidgets('scanner remains usable at ${size.width}x${size.height}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(page());

      final frame = tester.getRect(find.byKey(const Key('scanner_viewfinder')));
      final guide = tester.getRect(
        find.byKey(const Key('scanner_guidance_card')),
      );
      expect(frame.width, greaterThan(80));
      expect(frame.width, closeTo(frame.height, 0.1));
      expect(frame.left, greaterThanOrEqualTo(0));
      expect(frame.right, lessThanOrEqualTo(size.width));
      expect(guide.right, lessThanOrEqualTo(size.width));
      if (size.width <= size.height) {
        expect(frame.bottom, lessThan(guide.top));
      } else {
        expect(frame.right, lessThan(guide.left));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, theme) in [
    (const Size(320, 480), KokeThemes.light),
    (const Size(640, 360), KokeThemes.dark),
  ]) {
    testWidgets('scanner frame and upload remain separate at 200% on $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(page(theme: theme));
      final frame = tester.getRect(find.byKey(const Key('scanner_viewfinder')));
      final guide = tester.getRect(
        find.byKey(const Key('scanner_guidance_card')),
      );
      final upload = tester.getRect(find.byKey(const Key('upload_qr_code')));
      expect(frame.width, greaterThan(80));
      expect(frame.overlaps(guide), isFalse);
      expect(frame.overlaps(upload), isFalse);
      expect(guide.overlaps(upload), isFalse);
      expect(upload.height, greaterThanOrEqualTo(48));
      expect(upload.bottom, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('detected QR is returned to the existing join caller', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => KokeQrScannerPage(
                      previewBuilder: (onQr) => Center(
                        child: TextButton(
                          onPressed: () => onQr(invitation()),
                          child: const Text('Simulate detected QR'),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open scanner'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open scanner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate detected QR'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(selectQrInvitation(qrCodes([result!])), result);
    expect(find.text('Open scanner'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'image QR selection validates and rejects ambiguous or expired offers',
    () {
      final current = invitation();
      expect(selectQrInvitation(qrCodes([current])), current);
      expect(selectQrInvitation(qrCodes([current, current])), current);
      expect(
        () => selectQrInvitation(
          qrCodes([current, invitation(invitationId: 'x')]),
        ),
        throwsA(
          isA<QrSelectionException>().having(
            (error) => error.failure,
            'failure',
            QrSelectionFailure.multiple,
          ),
        ),
      );
      expect(
        () => selectQrInvitation(qrCodes([invitation(expiry: 1)])),
        throwsA(
          isA<QrSelectionException>().having(
            (error) => error.failure,
            'failure',
            QrSelectionFailure.expired,
          ),
        ),
      );
      expect(
        () => selectQrInvitation(const BarcodeCapture()),
        throwsA(
          isA<QrSelectionException>().having(
            (error) => error.failure,
            'failure',
            QrSelectionFailure.noQr,
          ),
        ),
      );
      expect(
        () => selectQrInvitation(qrCodes(['https://example.com'])),
        throwsA(
          isA<QrSelectionException>().having(
            (error) => error.failure,
            'failure',
            QrSelectionFailure.invalid,
          ),
        ),
      );
      expect(
        () => selectQrInvitation(
          qrCodes([
            jsonEncode({
              ...jsonDecode(current) as Map<String, dynamic>,
              'cert_sha256': 'bad',
            }),
          ]),
        ),
        throwsA(
          isA<QrSelectionException>().having(
            (error) => error.failure,
            'failure',
            QrSelectionFailure.invalid,
          ),
        ),
      );
    },
  );

  testWidgets('gallery QR returns through the same join caller', (
    tester,
  ) async {
    String? result;
    var picks = 0;
    var analyses = 0;
    final raw = invitation();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => KokeQrScannerPage(
                      previewBuilder: (_) =>
                          const ColoredBox(color: Color(0xFF30445D)),
                      pickImagePath: () async {
                        picks++;
                        return '/temporary/qr.png';
                      },
                      analyzeImage: (path) async {
                        analyses++;
                        expect(path, '/temporary/qr.png');
                        return qrCodes([raw]);
                      },
                    ),
                  ),
                );
              },
              child: const Text('Open scanner'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open scanner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload QR Code'));
    await tester.pumpAndSettle();
    expect(result, raw);
    expect(picks, 1);
    expect(analyses, 1);
  });

  testWidgets(
    'cancel and image failure restore camera and prevent duplicate picks',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final pending = Completer<String?>();
      var picks = 0;
      await tester.pumpWidget(
        page(
          previewBuilder: (_) => const ColoredBox(
            key: Key('camera_preview'),
            color: Color(0xFF30445D),
          ),
          pickImagePath: () {
            picks++;
            return pending.future;
          },
          analyzeImage: (_) async => const BarcodeCapture(),
        ),
      );
      expect(find.byKey(const Key('camera_preview')), findsOneWidget);
      await tester.tap(find.text('Upload QR Code'));
      await tester.pump();
      expect(find.byKey(const Key('camera_preview')), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Upload QR Code'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('upload_qr_code')))
            .onPressed,
        isNull,
      );
      expect(picks, 1);
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('camera_preview')), findsOneWidget);

      await tester.pumpWidget(
        page(
          previewBuilder: (_) => const ColoredBox(
            key: Key('camera_preview'),
            color: Color(0xFF30445D),
          ),
          pickImagePath: () async => '/temporary/no-qr.png',
          analyzeImage: (_) async => const BarcodeCapture(),
        ),
      );
      await tester.tap(find.text('Upload QR Code'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No QR code found'), findsOneWidget);
      expect(find.byKey(const Key('camera_preview')), findsOneWidget);
      final retry = find.byKey(const Key('upload_qr_code'));
      final notice = tester.getRect(find.byType(SnackBar));
      expect(notice.bottom, lessThanOrEqualTo(tester.getRect(retry).top));
      expect(retry.hitTestable(), findsOneWidget);
    },
  );

  testWidgets('decoder exception restores the camera', (tester) async {
    await tester.pumpWidget(
      page(
        previewBuilder: (_) => const ColoredBox(
          key: Key('camera_preview'),
          color: Color(0xFF30445D),
        ),
        pickImagePath: () async => '/temporary/unreadable.png',
        analyzeImage: (_) async => throw const FormatException('unreadable'),
      ),
    );
    await tester.tap(find.text('Upload QR Code'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to read this image'), findsOneWidget);
    expect(find.byKey(const Key('camera_preview')), findsOneWidget);
  });
}
