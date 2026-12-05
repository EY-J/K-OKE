import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';

enum KokeSkeletonKind { song, search, library, queue }

/// One restrained shimmer per visible group, rather than one ticker per row.
class KokeSkeletonRows extends StatefulWidget {
  const KokeSkeletonRows({super.key, this.count = 3,
    this.kind = KokeSkeletonKind.song});

  final int count;
  final KokeSkeletonKind kind;

  @override
  State<KokeSkeletonRows> createState() => _KokeSkeletonRowsState();
}

class _KokeSkeletonRowsState extends State<KokeSkeletonRows>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController shimmer = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1600));
  bool foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (mounted) _syncAnimation();
  }

  void _syncAnimation() {
    final enabled = foreground && TickerMode.valuesOf(context).enabled &&
        !KokeMotion.reduced(context);
    if (enabled && !shimmer.isAnimating) {
      shimmer.repeat();
    } else if (!enabled && shimmer.isAnimating) {
      shimmer.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final base = colors.surfaceAlt;
    final highlight = Color.lerp(base, colors.muted, .13)!;
    final rows = Column(children: [
      for (var index = 0; index < widget.count; index++) ...[
        if (index > 0) const SizedBox(height: 8),
        _SkeletonRow(kind: widget.kind),
      ],
    ]);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: shimmer,
        child: rows,
        builder: (context, child) => ShaderMask(
          key: const Key('koke_skeleton_shimmer'),
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-2.2 + shimmer.value * 4.4, 0),
            end: Alignment(-1.2 + shimmer.value * 4.4, 0),
            colors: [base, highlight, base],
          ).createShader(bounds),
          child: child,
        ),
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.kind});
  final KokeSkeletonKind kind;

  @override
  Widget build(BuildContext context) {
    final padded = kind != KokeSkeletonKind.song;
    final leading = kind == KokeSkeletonKind.search ? 56.0 : 40.0;
    final row = Row(children: [
      _Block(width: leading, height: leading, radius: 10),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FractionallySizedBox(widthFactor: .82, alignment: Alignment.centerLeft,
            child: _Block(height: 15)),
          const SizedBox(height: 9),
          const FractionallySizedBox(widthFactor: .56, alignment: Alignment.centerLeft,
            child: _Block(height: 11)),
        ],
      )),
      const SizedBox(width: 12),
      const _Block(width: 34, height: 34, radius: 17),
    ]);
    return Semantics(
      label: 'Loading songs',
      child: ExcludeSemantics(child: Container(
        key: Key('koke_skeleton_${kind.name}_row'),
        constraints: BoxConstraints(minHeight: padded ? 76 : 65),
        padding: padded ? const EdgeInsets.all(10) :
            const EdgeInsets.symmetric(vertical: 7),
        child: row,
      )),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({this.width, required this.height, this.radius = 5});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width, height: height,
    decoration: BoxDecoration(color: Colors.white,
      borderRadius: BorderRadius.circular(radius)),
  );
}
