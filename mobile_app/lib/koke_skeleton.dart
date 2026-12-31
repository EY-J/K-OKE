import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';
import 'song_row.dart';

enum KokeSkeletonKind { song, songbook, search, library, queue }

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
          if (index > 0 && kind == KokeSkeletonKind.search)
            const SizedBox(height: 1)
          else if (index > 0 && kind == KokeSkeletonKind.queue)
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
    final scaler = MediaQuery.textScalerOf(context);
    final cardHeight = KokeHomeCard.height(scaler);
    final singleColumn = KokeHomeCard.prefersSingleColumn(scaler);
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
                        if (singleColumn) ...[
                          _Block(height: cardHeight, radius: KokeHomeCard.radius),
                          const SizedBox(height: KokeSpace.md),
                          _Block(height: cardHeight, radius: KokeHomeCard.radius),
                        ] else
                          Row(
                            children: [
                              Expanded(
                                child: _Block(
                                  height: cardHeight,
                                  radius: KokeHomeCard.radius,
                                ),
                              ),
                              const SizedBox(width: KokeSpace.md),
                              Expanded(
                                child: _Block(
                                  height: cardHeight,
                                  radius: KokeHomeCard.radius,
                                ),
                              ),
                            ],
                          ),
                      ],
                      const SizedBox(height: 24),
                      if (singleColumn)
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Block(width: 134, height: 18),
                            SizedBox(height: KokeSpace.md),
                            _Block(width: 84, height: 16),
                          ],
                        )
                      else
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
    duration: const Duration(milliseconds: 2200),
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
    final highlight = Color.lerp(base, colors.muted, .09)!;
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
    final songbook = kind == KokeSkeletonKind.songbook;
    final queue = kind == KokeSkeletonKind.queue;
    final textTheme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final title = textTheme.titleMedium!;
    final metadata = (songbook ? textTheme.bodyMedium : textTheme.bodySmall)!;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FractionallySizedBox(
          widthFactor: .82,
          alignment: Alignment.centerLeft,
          child: _Block(
            height: scaler.scale(title.fontSize!) * (title.height ?? 1.3),
          ),
        ),
        const SizedBox(height: KokeSpace.xs),
        FractionallySizedBox(
          widthFactor: .56,
          alignment: Alignment.centerLeft,
          child: _Block(
            height: scaler.scale(metadata.fontSize!) * (metadata.height ?? 1.4),
          ),
        ),
      ],
    );
    final leading = songbook
        ? Container(
            width: 56,
            padding: const EdgeInsetsDirectional.only(start: KokeSpace.md),
            alignment: AlignmentDirectional.centerStart,
            child: const _Block(width: 36, height: 14, radius: 4),
          )
        : _Block(
            width: switch (kind) {
              KokeSkeletonKind.library => 48,
              KokeSkeletonKind.queue => 28,
              _ => 36,
            },
            height: queue ? 28 : 36,
            radius: KokeSpace.sm,
          );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!songbook)
          const SizedBox(
            width: 48,
            height: 48,
            child: Center(child: _Block(width: 20, height: 20, radius: 10)),
          ),
        if (search)
          const SizedBox(
            width: 48,
            height: 48,
            child: Center(child: _Block(width: 22, height: 22, radius: 5)),
          )
        else if (!queue)
          const SizedBox(
            width: 48,
            height: 48,
            child: Center(child: _Block(width: 24, height: 24, radius: 12)),
          ),
      ],
    );
    if (search) {
      return Padding(
        key: const Key('koke_skeleton_search_row'),
        padding: const EdgeInsetsDirectional.only(
          start: KokeSpace.lg,
          top: KokeSpace.md,
          bottom: KokeSpace.md,
        ),
        child: Row(
          children: [
            Expanded(child: details),
            const SizedBox(width: KokeSpace.xs),
            actions,
          ],
        ),
      );
    }
    return Container(
      key: Key('koke_skeleton_${kind.name}_row'),
      constraints: library ? const BoxConstraints(minHeight: 72) : null,
      padding: EdgeInsets.symmetric(
        horizontal: queue
            ? KokeSpace.md
            : library
            ? KokeSpace.lg
            : 0,
        vertical: queue || songbook ? KokeSpace.md : KokeSpace.sm,
      ),
      child: queue || songbook
          ? SongCardLayout(
              minInlineWidth: songbook ? SongCardLayout.songbookInlineWidth : 0,
              leading: leading,
              details: details,
              actions: actions,
            )
          : Row(
              children: [
                leading,
                const SizedBox(width: KokeSpace.sm),
                Expanded(child: details),

                actions,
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
