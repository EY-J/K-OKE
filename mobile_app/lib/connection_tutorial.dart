import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';

/// Decorative pairing guide. The abstract matrix is deliberately not a QR
/// code; the scannable invitation remains on the TV in the existing V2 flow.
class ConnectionTutorial extends StatefulWidget {
  const ConnectionTutorial({super.key, required this.joined});

  final bool joined;

  @override
  State<ConnectionTutorial> createState() => _ConnectionTutorialState();
}

class _ConnectionTutorialState extends State<ConnectionTutorial>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.joined) _scan.forward();
  }

  @override
  void didUpdateWidget(covariant ConnectionTutorial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.joined == widget.joined) return;
    if (widget.joined) {
      _scan.stop();
    } else {
      _scan.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (KokeMotion.reduced(context)) _scan.stop();
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: Theme.of(context).brightness == Brightness.dark
            ? [
                KokeColors.of(context).surface,
                KokeColors.of(context).background,
              ]
            : [
                KokeColors.of(context).surface,
                KokeColors.of(context).surfaceAlt,
              ],
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: KokeColors.of(context).border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x22000000),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CONNECT TO TV',
            style: TextStyle(
              color: KokeColors.of(context).highlight,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
            ),
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) => Semantics(
              label: widget.joined
                  ? 'Phone and TV connected illustration'
                  : 'Illustration of a phone scanning the QR shown on a TV',
              child: SizedBox(
                key: const Key('connection_illustration'),
                width: constraints.maxWidth,
                height: math.min(
                  (constraints.maxWidth * .61).clamp(120.0, 242.0),
                  MediaQuery.sizeOf(context).height * .35,
                ),
                child: AnimatedBuilder(
                  animation: _scan,
                  builder: (context, _) => AnimatedSwitcher(
                    duration: KokeMotion.duration(context, KokeMotion.carousel),
                    child: CustomPaint(
                      key: ValueKey(widget.joined),
                      painter: _DeviceIllustration(
                        joined: widget.joined,
                        progress: _scan.value,
                        accent: KokeColors.of(context).cyan,
                        outline: KokeColors.of(context).muted,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: AnimatedSwitcher(
              duration: KokeMotion.duration(context, KokeMotion.carousel),
              child: Text(
                widget.joined
                    ? "Your phone is connected. You're ready to sing!"
                    : 'Scan the QR code shown on your TV to connect.',
                key: ValueKey(widget.joined),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: KokeColors.of(context).text,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _DeviceIllustration extends CustomPainter {
  const _DeviceIllustration({
    required this.joined,
    required this.progress,
    required this.accent,
    required this.outline,
  });

  final bool joined;
  final double progress;
  final Color accent;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 340, size.height / 230);
    canvas.save();
    canvas.translate(
      (size.width - 340 * scale) / 2,
      (size.height - 230 * scale) / 2,
    );
    canvas.scale(scale);
    _drawTv(canvas);
    _drawConnection(canvas);
    _drawPhone(canvas);
    canvas.restore();
  }

  void _drawTv(Canvas canvas) {
    final frame = RRect.fromRectAndRadius(
      const Rect.fromLTWH(104, 25, 220, 160),
      const Radius.circular(13),
    );
    canvas.drawRRect(frame, Paint()..color = const Color(0xFF223F60));
    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = outline,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(109, 30, 210, 141),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xFF07162D),
    );
    final stand = Paint()
      ..color = const Color(0xFF456C8E)
      ..strokeWidth = 2;
    canvas.drawLine(const Offset(203, 185), const Offset(196, 207), stand);
    canvas.drawLine(const Offset(224, 185), const Offset(231, 207), stand);
    canvas.drawLine(const Offset(180, 207), const Offset(247, 207), stand);
    _label(canvas, 'K-OKE', const Offset(122, 43), 10, const Color(0xFFB8CDE0));
    _drawQrMotif(canvas, const Offset(192, 72));
    if (joined) {
      canvas.drawCircle(
        const Offset(263, 68),
        9,
        Paint()..color = const Color(0xFF123D4D),
      );
      canvas.drawCircle(
        const Offset(263, 68),
        9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = accent,
      );
      final check = Path()
        ..moveTo(259, 68)
        ..lineTo(262, 71)
        ..lineTo(267, 65);
      canvas.drawPath(
        check,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = accent,
      );
    } else {
      final y = 73 + 66 * Curves.easeInOut.transform(progress);
      canvas.drawLine(
        Offset(191, y),
        Offset(258, y),
        Paint()
          ..color = accent.withValues(alpha: .7)
          ..strokeWidth = 1.3,
      );
    }
  }

  void _drawQrMotif(Canvas canvas, Offset origin) {
    // No finder patterns or encoded data: this cannot be used to join.
    final module = Paint()..color = accent;
    for (var row = 0; row < 7; row++) {
      for (var col = 0; col < 7; col++) {
        if ((row * 5 + col * 3 + row * col) % 4 == 0) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(origin.dx + col * 9, origin.dy + row * 9, 6, 6),
            const Radius.circular(1),
          ),
          module,
        );
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(origin.dx + 20, origin.dy + 21, 23, 19),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF07162D),
    );
    _label(canvas, 'K', Offset(origin.dx + 27, origin.dy + 22), 15, accent);
  }

  void _drawConnection(Canvas canvas) {
    final path = Path()
      ..moveTo(120, 128)
      ..cubicTo(143, 120, 157, 111, 188, 105);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accent.withValues(alpha: joined ? .72 : .36),
    );
    canvas.drawCircle(
      const Offset(188, 105),
      2.2,
      Paint()..color = accent.withValues(alpha: .8),
    );
  }

  void _drawPhone(Canvas canvas) {
    final approach = joined
        ? 1.0
        : Curves.easeOutCubic.transform((progress * 2.6).clamp(0.0, 1.0));
    canvas.save();
    canvas.translate((1 - approach) * -9, (1 - approach) * 4);
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(28, 63, 98, 158),
      const Radius.circular(16),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF071225));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFF8DAAC4),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(33, 69, 88, 145),
        const Radius.circular(11),
      ),
      Paint()..color = const Color(0xFF0A2036),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(64, 71, 27, 3),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF38526B),
    );
    _label(canvas, 'CAMERA', const Offset(53, 86), 8, const Color(0xFF8FAFC6));
    final corners = Paint()
      ..color = accent
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final point in const [
      Offset(44, 111),
      Offset(111, 111),
      Offset(44, 176),
      Offset(111, 176),
    ]) {
      final right = point.dx > 80;
      final bottom = point.dy > 140;
      canvas.drawLine(
        point,
        Offset(point.dx + (right ? -11 : 11), point.dy),
        corners,
      );
      canvas.drawLine(
        point,
        Offset(point.dx, point.dy + (bottom ? -11 : 11)),
        corners,
      );
    }
    canvas.drawCircle(
      const Offset(77, 144),
      15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF5D93A4),
    );
    canvas.drawCircle(const Offset(77, 144), 3, Paint()..color = accent);
    if (joined) {
      canvas.drawCircle(
        const Offset(104, 193),
        9,
        Paint()..color = const Color(0xFF163F4C),
      );
      _label(canvas, '✓', const Offset(99, 184), 14, accent);
    } else {
      _label(
        canvas,
        'ALIGN WITH TV',
        const Offset(48, 191),
        7,
        const Color(0xFF9DB7CB),
      );
    }
    canvas.restore();
  }

  void _label(
    Canvas canvas,
    String text,
    Offset offset,
    double size,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w600,
          letterSpacing: .5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _DeviceIllustration oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.joined != joined ||
      oldDelegate.accent != accent ||
      oldDelegate.outline != outline;
}
