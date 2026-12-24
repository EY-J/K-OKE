import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

enum KokeSkeletonKind { song, search, library, queue }

/// One restrained shimmer per visible group, rather than one ticker per row.
class KokeSkeletonRows extends StatelessWidget {
  const KokeSkeletonRows({
    super.key,
    this.count = 3,
    this.kind = KokeSkeletonKind.song,
  });

  final int count;
  final KokeSkeletonKind kind;

  @override
  Widget build(BuildContext context) => _SkeletonShimmer(
    label: 'Loading songs',
    child: Column(
      children: [
        for (var index = 0; index < count; index++) ...[
          if (index > 0 &&
              (kind == KokeSkeletonKind.search ||
                  kind == KokeSkeletonKind.queue))
            const SizedBox(height: KokeSpace.sm),
          _SkeletonRow(kind: kind),
        ],
      ],
    ),
  );
}

/// A passive startup surface; the real Home is still gated by legal consent.
class KokeHomeSkeleton extends StatelessWidget {
  const KokeHomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final cardHeight = (MediaQuery.textScalerOf(context).scale(64) + 24)
        .clamp(88.0, double.infinity)
        .toDouble();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              key: const Key('koke_home_skeleton'),
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                _SkeletonShimmer(
                  label: 'Loading K-OKE',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          _Block(width: 42, height: 42, radius: 10),
                          SizedBox(width: 9),
                          _Block(width: 104, height: 25),
                          Spacer(),
                          _Block(width: 48, height: 48, radius: 24),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const _Block(height: 56, radius: 18),
                      const SizedBox(height: 20),
                      for (var row = 0; row < 2; row++) ...[
                        if (row > 0) const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _Block(height: cardHeight, radius: 15),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Block(height: cardHeight, radius: 15),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                      const Row(
                        children: [
                          _Block(width: 134, height: 18),
                          Spacer(),
                          _Block(width: 84, height: 16),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Block(width: 112, height: 18),
                            SizedBox(height: 6),
                            _Block(width: 174, height: 12),
                            SizedBox(height: 8),
                            _SkeletonRow(kind: KokeSkeletonKind.song),
                            _SkeletonRow(kind: KokeSkeletonKind.song),
                            _SkeletonRow(kind: KokeSkeletonKind.song),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fade in available content without retaining the loading placeholder.
class KokeContentFade extends StatelessWidget {
  const KokeContentFade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: .88, end: 1),
    duration: KokeMotion.duration(context, KokeMotion.standard),
    curve: KokeMotion.enter,
    child: child,
    builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
  );
}

class _SkeletonShimmer extends StatefulWidget {
  const _SkeletonShimmer({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  State<_SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<_SkeletonShimmer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late bool foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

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
    final enabled =
        foreground &&
        TickerMode.valuesOf(context).enabled &&
        !KokeMotion.reduced(context);
    if (enabled && !shimmer.isAnimating) {
      shimmer.repeat();
    } else if (!enabled && shimmer.isAnimating) {
      shimmer.stop();
      shimmer.value = 0;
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
    final highlight = Color.lerp(base, colors.muted, .12)!;
    return Semantics(
      label: widget.label,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: shimmer,
            child: widget.child,
            builder: (context, child) => ShaderMask(
              key: const Key('koke_skeleton_shimmer'),
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) {
                if (!shimmer.isAnimating) {
                  return LinearGradient(colors: [base, base])
                      .createShader(bounds);
                }
                return LinearGradient(
                  begin: Alignment(-2.2 + shimmer.value * 4.4, 0),
                  end: Alignment(-1.2 + shimmer.value * 4.4, 0),
                  colors: [base, highlight, base],
                ).createShader(bounds);
              },
              child: child,
            ),
          ),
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
    final search = kind == KokeSkeletonKind.search;
    final library = kind == KokeSkeletonKind.library;
    final song = kind == KokeSkeletonKind.song;
    final queue = kind == KokeSkeletonKind.queue;
    final leading = search
        ? 24.0
        : library
        ? 48.0
        : song
        ? 38.0
        : 40.0;
    return Container(
      key: Key('koke_skeleton_${kind.name}_row'),
      constraints: BoxConstraints(
        minHeight: queue
            ? 76
            : search || library
            ? 72
            : 65,
      ),
      padding: search
          ? const EdgeInsets.fromLTRB(12, 12, 8, 12)
          : library
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
          : queue
          ? const EdgeInsets.all(10)
          : const EdgeInsets.symmetric(vertical: 8),
      decoration: search
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white24),
            )
          : null,
      child: Row(
        children: [
          _Block(width: leading, height: song ? 36 : leading, radius: 10),
          SizedBox(width: search ? 8 : 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: .82,
                  alignment: Alignment.centerLeft,
                  child: _Block(height: 15),
                ),
                SizedBox(height: 6),
                FractionallySizedBox(
                  widthFactor: .56,
                  alignment: Alignment.centerLeft,
                  child: _Block(height: 11),
                ),
              ],
            ),
          ),
          if (search || library || song) ...[
            const SizedBox(
              width: 48,
              child: Center(child: _Block(width: 22, height: 22, radius: 11)),
            ),
            if (search)
              const SizedBox(
                width: 72,
                child: Center(child: _Block(width: 64, height: 28, radius: 14)),
              )
            else
              SizedBox(
                width: 48,
                child: Center(
                  child: _Block(
                    width: song ? 44 : 22,
                    height: song ? 44 : 22,
                    radius: song ? 22 : 11,
                  ),
                ),
              ),
          ] else ...[
            const SizedBox(width: 12),
            const _Block(width: 34, height: 34, radius: 17),
          ],
        ],
      ),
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
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}
