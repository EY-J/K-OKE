import 'dart:io';
import 'dart:math' as math;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'feasibility/shared_session.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

enum QrSelectionFailure { noQr, invalid, expired, multiple }

class QrSelectionException implements Exception {
  const QrSelectionException(this.failure);

  final QrSelectionFailure failure;

  String get message => switch (failure) {
    QrSelectionFailure.noQr =>
      'No QR code found in this image. Please try another image.',
    QrSelectionFailure.invalid =>
      'This QR code is not a valid K-OKE invitation.',
    QrSelectionFailure.expired =>
      'This invitation has expired. Please get a new QR code from your TV.',
    QrSelectionFailure.multiple =>
      'Multiple TV invitations found. Please choose an image with one QR code.',
  };
}

/// Camera and gallery results pass through the same invitation validator.
String selectQrInvitation(BarcodeCapture? capture, {DateTime? now}) {
  final instant = (now ?? DateTime.now()).toUtc();
  final codes =
      capture?.barcodes
          .where((barcode) => barcode.format == BarcodeFormat.qrCode)
          .toList() ??
      const <Barcode>[];
  if (codes.isEmpty) {
    throw const QrSelectionException(QrSelectionFailure.noQr);
  }
  final valid = <String, String>{};
  var expired = false;
  for (final code in codes) {
    final raw = code.rawValue;
    if (raw == null || raw.length > 8192) continue;
    try {
      final invitation = SharedInvitation.parse(raw, now: instant);
      final identity =
          '${invitation.tvId}|${invitation.sessionId}|${invitation.invitationId}';
      valid.putIfAbsent(identity, () => raw);
    } catch (_) {
      // Classify expiry only after confirming every other invitation field.
      try {
        final parsed = SharedInvitation.parse(
          raw,
          now: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        );
        if (!parsed.isCurrentAt(instant)) expired = true;
      } catch (_) {
        // Unrelated or malformed QR codes remain invalid.
      }
    }
  }
  if (valid.length > 1) {
    throw const QrSelectionException(QrSelectionFailure.multiple);
  }
  if (valid.isNotEmpty) return valid.values.single;
  throw QrSelectionException(
    expired ? QrSelectionFailure.expired : QrSelectionFailure.invalid,
  );
}

/// Keeps the camera and QR result handling separate from the visual overlay.
class KokeQrScannerPage extends StatefulWidget {
  const KokeQrScannerPage({
    super.key,
    this.previewBuilder,
    this.pickImagePath,
    this.analyzeImage,
  });

  /// Allows widget tests to render the scanner without opening a device camera.
  final Widget Function(ValueChanged<String> onQr)? previewBuilder;
  final Future<String?> Function()? pickImagePath;
  final Future<BarcodeCapture?> Function(String path)? analyzeImage;

  @override
  State<KokeQrScannerPage> createState() => _KokeQrScannerPageState();
}

class _KokeQrScannerPageState extends State<KokeQrScannerPage> {
  bool _uploadBusy = false;
  bool _completed = false;
  DateTime? _lastCameraError;
  String? _pickedCachePath;

  Future<String?> _pickImagePath() async {
    final picker = ImagePickerPlatform.instance;
    if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 4096,
      maxHeight: 4096,
    );
    // Android's image picker returns an app-cache copy, not the gallery file.
    _pickedCachePath = image?.path;
    return _pickedCachePath;
  }

  Future<BarcodeCapture?> _analyzeImage(String path) => MobileScannerPlatform
      .instance
      .analyzeImage(path, formats: const [BarcodeFormat.qrCode]);

  void _showError(String message) {
    if (!mounted) return;
    KokeNotice.show(
      context,
      content: Text(message),
      tone: KokeNoticeTone.error,
    );
  }

  void _finishCapture(BarcodeCapture capture, {required bool uploaded}) {
    if (_completed || (!uploaded && _uploadBusy)) return;
    try {
      final raw = selectQrInvitation(capture);
      _completed = true;
      if (mounted) Navigator.of(context).pop(raw);
    } on QrSelectionException catch (error) {
      if (uploaded) {
        _showError(error.message);
      } else {
        final now = DateTime.now();
        if (_lastCameraError == null ||
            now.difference(_lastCameraError!) > const Duration(seconds: 3)) {
          _lastCameraError = now;
          _showError(error.message);
        }
      }
    }
  }

  Future<void> _uploadQr() async {
    if (_uploadBusy || _completed) return;
    setState(() => _uploadBusy = true);
    try {
      final path = await (widget.pickImagePath?.call() ?? _pickImagePath());
      if (!mounted || path == null) return;
      final capture =
          await (widget.analyzeImage?.call(path) ?? _analyzeImage(path));
      if (!mounted) return;
      _finishCapture(capture ?? const BarcodeCapture(), uploaded: true);
    } catch (_) {
      _showError('Unable to read this image. Please try another one.');
    } finally {
      final cachePath = _pickedCachePath;
      _pickedCachePath = null;
      if (Platform.isAndroid && cachePath != null) {
        try {
          await File(cachePath).delete();
        } catch (_) {
          // The OS also manages this temporary cache; never delete gallery data.
        }
      }
      if (mounted && !_completed) setState(() => _uploadBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const colors = KokeColors.dark;

    void finishScan(String raw) {
      _finishCapture(
        BarcodeCapture(
          barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: raw)],
        ),
        uploaded: false,
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        toolbarHeight: KokeType.toolbarHeight(context),
        backgroundColor: colors.background,
        foregroundColor: colors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: Border(bottom: BorderSide(color: colors.border)),
        titleSpacing: 0,
        leading: KokeButtons.appBarLeading(context),
        title: Text(
          'Scan TV QR',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: colors.text),
        ),
        actions: [
          if (MediaQuery.sizeOf(context).width >= 350)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Center(
                child: Image.asset(
                  'assets/branding/K-OKE.png',
                  width: 30,
                  height: 30,
                  fit: BoxFit.contain,
                  semanticLabel: 'K-OKE',
                ),
              ),
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_uploadBusy)
            const ColoredBox(
              color: Color(0xFF101D32),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            widget.previewBuilder?.call(finishScan) ??
                MobileScanner(
                  onDetect: (capture) {
                    if (capture.barcodes.isNotEmpty) {
                      _finishCapture(capture, uploaded: false);
                    }
                  },
                ),
          const _ScannerVisualOverlay(),
        ],
      ),
      bottomNavigationBar: ColoredBox(
        color: colors.background,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.symmetric(horizontal: KokeSpace.lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KokeSpace.md),
            child: Align(
              alignment: Alignment.center,
              heightFactor: 1,
              child: OutlinedButton.icon(
                key: const Key('upload_qr_code'),
                onPressed: _uploadBusy ? null : _uploadQr,
                icon: const FaIcon(FontAwesomeIcons.solidImages, size: 19),
                label: const Text(
                  'Upload QR Code',
                  textAlign: TextAlign.center,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.cyan,
                  disabledForegroundColor: colors.muted,
                  backgroundColor: colors.surface,
                  side: BorderSide(color: colors.cyan.withValues(alpha: .36)),
                  minimumSize: const Size(220, 48),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScannerVisualOverlay extends StatelessWidget {
  const _ScannerVisualOverlay();

  @override
  Widget build(BuildContext context) {
    const colors = KokeColors.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.background.withValues(alpha: .76),
                  colors.background.withValues(alpha: .08),
                  colors.background.withValues(alpha: .08),
                  colors.background.withValues(alpha: .78),
                ],
                stops: const [0, .28, .64, 1],
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              KokeSpace.lg,
              KokeSpace.md,
              KokeSpace.lg,
              0,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final landscape = constraints.maxWidth > constraints.maxHeight;
                final type = Theme.of(context).textTheme;
                final instruction = Text(
                  'Center the TV QR',
                  textAlign: TextAlign.center,
                  style: type.labelLarge?.copyWith(color: colors.text),
                );
                final guide = IgnorePointer(
                  child: Container(
                    key: const Key('scanner_guidance_card'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(KokeSpace.sm),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      border: Border.all(color: colors.border),
                      borderRadius: BorderRadius.circular(KokeSpace.md),
                    ),
                    child: Text(
                      'Next, enter the Shared PIN.',
                      textAlign: TextAlign.center,
                      style: type.bodySmall?.copyWith(color: colors.text),
                    ),
                  ),
                );
                final cameraGuide = Column(
                  children: [
                    instruction,
                    const SizedBox(height: KokeSpace.sm),
                    const Expanded(child: _ScannerFrame()),
                  ],
                );
                return Column(
                  children: [
                    if (landscape)
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(child: cameraGuide),
                            const SizedBox(width: KokeSpace.lg),
                            Expanded(child: Center(child: guide)),
                          ],
                        ),
                      )
                    else ...[
                      Expanded(child: cameraGuide),
                      const SizedBox(height: KokeSpace.sm),
                      guide,
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ScannerFrame extends StatelessWidget {
  const _ScannerFrame();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, space) {
        final size = math.max(
          0.0,
          math.min(330.0, math.min(space.maxWidth - 8, space.maxHeight - 8)),
        );
        return Center(
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              key: const Key('scanner_viewfinder'),
              painter: _ViewfinderPainter(KokeColors.dark.cyan),
            ),
          ),
        );
      },
    ),
  );
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 6.0;
    final top = 6.0;
    final right = size.width - 6;
    final bottom = size.height - 6;
    if (right <= left || bottom <= top) return;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(left, top, right, bottom),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = accent.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final length = math.min(32.0, (right - left) / 4);
    final radius = math.min(12.0, length / 2);
    final corners = [
      Path()
        ..moveTo(left, top + length)
        ..lineTo(left, top + radius)
        ..quadraticBezierTo(left, top, left + radius, top)
        ..lineTo(left + length, top),
      Path()
        ..moveTo(right - length, top)
        ..lineTo(right - radius, top)
        ..quadraticBezierTo(right, top, right, top + radius)
        ..lineTo(right, top + length),
      Path()
        ..moveTo(left, bottom - length)
        ..lineTo(left, bottom - radius)
        ..quadraticBezierTo(left, bottom, left + radius, bottom)
        ..lineTo(left + length, bottom),
      Path()
        ..moveTo(right - length, bottom)
        ..lineTo(right - radius, bottom)
        ..quadraticBezierTo(right, bottom, right, bottom - radius)
        ..lineTo(right, bottom - length),
    ];
    for (final corner in corners) {

      canvas.drawPath(
        corner,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
