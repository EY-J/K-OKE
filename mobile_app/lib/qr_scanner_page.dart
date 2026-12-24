import 'dart:io';
import 'dart:math' as math;

import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'feasibility/shared_session.dart';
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
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: KokeColors.dark.surface,
        behavior: SnackBarBehavior.floating,
      ),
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
        title: Text(
          'Scan TV session QR',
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
          const IgnorePointer(child: _ScannerVisualOverlay()),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('upload_qr_code'),
                      onPressed: _uploadBusy ? null : _uploadQr,
                      icon: const Icon(Icons.photo_library_outlined, size: 19),
                      label: const Text('Upload QR Code'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.cyan,
                        backgroundColor: colors.surface,
                        side: BorderSide(
                          color: colors.cyan.withValues(alpha: 0.36),
                        ),
                        minimumSize: const Size(220, 48),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select a QR code image from your gallery.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerVisualOverlay extends StatelessWidget {
  const _ScannerVisualOverlay();

  @override
  Widget build(BuildContext context) {
    const colors = KokeColors.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.background.withValues(alpha: 0.76),
            colors.background.withValues(alpha: 0.08),
            colors.background.withValues(alpha: 0.08),
            colors.background.withValues(alpha: 0.78),
          ],
          stops: const [0, 0.28, 0.64, 1],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final landscape = constraints.maxWidth > constraints.maxHeight;
            final compact = landscape || constraints.maxHeight < 540;
            final frame = LayoutBuilder(
              builder: (context, space) {
                final size = math.max(
                  0.0,
                  math.min(
                    330.0,
                    math.min(space.maxWidth - 8, space.maxHeight - 8),
                  ),
                );
                return Center(
                  child: SizedBox.square(
                    dimension: size,
                    child: CustomPaint(
                      key: const Key('scanner_viewfinder'),
                      painter: _ViewfinderPainter(colors.cyan),
                    ),
                  ),
                );
              },
            );
            final instruction = _scanInstruction(
              context,
              colors,
              compact: compact,
            );
            final guide = _guidanceCard(context, colors, compact: compact);

            if (landscape) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 78),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          instruction,
                          const SizedBox(height: 8),
                          Expanded(child: frame),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(child: Center(child: guide)),
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                children: [
                  instruction,
                  const SizedBox(height: 12),
                  Expanded(child: frame),
                  const SizedBox(height: 12),
                  guide,
                  const SizedBox(height: 78),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _scanInstruction(
    BuildContext context,
    KokeColors colors, {
    required bool compact,
  }) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(Icons.center_focus_strong_rounded, color: colors.cyan, size: 20),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          'Align the TV QR inside the frame',
          maxLines: 2,
          textAlign: TextAlign.center,
          style:
              (compact
                      ? Theme.of(context).textTheme.labelLarge
                      : Theme.of(context).textTheme.titleMedium)
                  ?.copyWith(color: colors.text),
        ),
      ),
    ],
  );

  Widget _guidanceCard(
    BuildContext context,
    KokeColors colors, {
    required bool compact,
  }) => Container(
    key: const Key('scanner_guidance_card'),
    width: double.infinity,
    padding: EdgeInsets.all(compact ? 12 : 16),
    decoration: BoxDecoration(
      color: colors.surface.withValues(alpha: 0.92),
      border: Border.all(color: colors.cyan.withValues(alpha: 0.28)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.tv_rounded, color: colors.cyan, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Point your camera at the QR shown on the TV.',
                style:
                    (compact
                            ? Theme.of(context).textTheme.labelMedium
                            : Theme.of(context).textTheme.titleSmall)
                        ?.copyWith(color: colors.text),
              ),
              SizedBox(height: compact ? 5 : 9),
              Text(
                compact
                    ? 'Keep the QR fully visible and your phone steady. Enter the Shared PIN when prompted.'
                    : 'Make sure the TV QR is fully visible. Keep your phone steady while scanning. Enter the Shared PIN when prompted.',
                style:
                    (compact
                            ? Theme.of(context).textTheme.labelSmall
                            : Theme.of(context).textTheme.bodySmall)
                        ?.copyWith(
                          color: colors.muted,
                          fontWeight: FontWeight.w400,
                        ),
              ),
            ],
          ),
        ),
      ],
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
          ..color = accent.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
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
