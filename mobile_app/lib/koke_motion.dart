import 'dart:ui' show ImageFilter;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_theme.dart';

/// Shared, short motion timings for the phone UI. Platform reduced-motion
/// settings take precedence over every decorative transition.
abstract final class KokeMotion {
  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 230);
  static const screen = Duration(milliseconds: 260);
  static const carousel = Duration(milliseconds: 300);
  static const enter = Curves.easeOutCubic;
  static const exit = Curves.easeInCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  static Duration duration(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;
}

enum KokeNoticeTone { success, warning, error, info }

/// One presentation for transient messages. SnackBar's built-in entrance and
/// dismissal preserve accessibility announcements.
abstract final class KokeNotice {
  static Color get surface => KokeColors.dark.surface;
  static Color get border => KokeColors.dark.border;
  static Color get primary => KokeColors.dark.text;
  static Color get secondary => KokeColors.dark.muted;
  static Color get cyan => KokeColors.dark.cyan;
  static Color get red => KokeColors.dark.error;

  static Color accent(
    KokeNoticeTone tone, {
    KokeColors colors = KokeColors.dark,
  }) => switch (tone) {
    KokeNoticeTone.success => colors.connected,
    KokeNoticeTone.info => colors.cyan,
    KokeNoticeTone.warning =>
      colors.background.computeLuminance() > .5
          ? const Color(0xFFA46B22)
          : const Color(0xFFD9A95C),
    KokeNoticeTone.error => colors.error,
  };

  static FaIconData icon(KokeNoticeTone tone) => switch (tone) {
    KokeNoticeTone.success => FontAwesomeIcons.solidCircleCheck,
    KokeNoticeTone.warning => FontAwesomeIcons.triangleExclamation,
    KokeNoticeTone.error => FontAwesomeIcons.circleExclamation,
    KokeNoticeTone.info => FontAwesomeIcons.circleInfo,
  };

  static Duration duration(KokeNoticeTone tone) => switch (tone) {
    KokeNoticeTone.success => const Duration(milliseconds: 2300),
    KokeNoticeTone.info => const Duration(seconds: 2),
    KokeNoticeTone.warning => const Duration(milliseconds: 3300),
    KokeNoticeTone.error => const Duration(milliseconds: 3500),
  };

  static void showMessage(
    BuildContext context, {
    required String title,
    required String detail,
    String? meta,
    int detailMaxLines = 2,
    KokeNoticeTone tone = KokeNoticeTone.info,
  }) {
    final colors = KokeColors.of(context);
    show(
      context,
      tone: tone,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.start,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: colors.text),
          ),
          const SizedBox(height: 3),
          Text(
            detail,
            maxLines: detailMaxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.start,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.muted),
          ),
          if (meta != null) ...[
            const SizedBox(height: 2),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.start,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.cyan),
            ),
          ],
        ],
      ),
    );
  }

  /// Estimate the natural width of the notice content before SnackBar lays it
  /// out. Current call sites supply Text or small Rows/Columns of Text.
  static double? _contentWidth(
    BuildContext context,
    Widget widget,
    TextStyle baseStyle,
  ) {
    if (widget is Text) {
      final painter = TextPainter(
        text: TextSpan(
          style: baseStyle.merge(widget.style),
          children: [widget.textSpan ?? TextSpan(text: widget.data)],
        ),
        textDirection: widget.textDirection ?? Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }
    if (widget is Flexible) {
      return _contentWidth(context, widget.child, baseStyle);
    }
    if (widget is SizedBox) {
      if (widget.width != null) return widget.width;
      return widget.child == null
          ? 0
          : _contentWidth(context, widget.child!, baseStyle);
    }
    if (widget is Padding) {
      final childWidth = widget.child == null
          ? 0.0
          : _contentWidth(context, widget.child!, baseStyle);
      return childWidth == null ? null : childWidth + widget.padding.horizontal;
    }
    if (widget is Row) {
      var width = 0.0;
      for (final child in widget.children) {
        final childWidth = _contentWidth(context, child, baseStyle);
        if (childWidth == null) return null;
        width += childWidth;
      }
      return width;
    }
    if (widget is Column) {
      var width = 0.0;
      for (final child in widget.children) {
        final childWidth = _contentWidth(context, child, baseStyle);
        if (childWidth == null) return null;
        if (childWidth > width) width = childWidth;
      }
      return width;
    }
    return null;
  }

  static void show(
    BuildContext context, {
    required Widget content,
    KokeNoticeTone tone = KokeNoticeTone.info,
  }) {
    final colors = KokeColors.of(context);
    final noticeAccent = accent(tone, colors: colors);
    final messenger = ScaffoldMessenger.of(context);
    final maxWidth = (MediaQuery.sizeOf(context).width - 32)
        .clamp(0.0, 340.0)
        .toDouble();
    final textStyle =
        (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
          color: colors.text,
          fontWeight: content is Text ? FontWeight.w600 : FontWeight.w400,
        );
    final naturalContentWidth = _contentWidth(context, content, textStyle);
    const horizontalPadding = 12.0;
    const iconWidth = 21.0;
    const iconGap = 8.0;
    // Give short labels room for font rounding without widening long notices.
    const shortLabelAllowance = 12.0;
    final width = naturalContentWidth == null
        ? maxWidth
        : (naturalContentWidth +
                  horizontalPadding * 2 +
                  iconWidth +
                  iconGap +
                  2 +
                  shortLabelAllowance)
              .clamp(0.0, maxWidth)
              .toDouble();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: width,
        duration: duration(tone),
        elevation: 4,
        padding: const EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 11,
        ),
        backgroundColor: colors.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border, width: 0.8),
        ),
        content: TweenAnimationBuilder<double>(
          key: const Key('koke_notice_fade'),
          duration: KokeMotion.duration(context, KokeMotion.fast),
          tween: Tween(begin: 0, end: 1),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 21,
                child: Center(
                  child: FaIcon(icon(tone), color: noticeAccent, size: 21),
                ),
              ),
              const SizedBox(width: iconGap),
              Expanded(
                child: DefaultTextStyle.merge(
                  style: textStyle,
                  textAlign: TextAlign.start,
                  child: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adds touch feedback without taking ownership of the child's action.
class KokePressScale extends StatefulWidget {
  const KokePressScale({
    super.key,
    this.child,
    this.builder,
    this.enabled = true,
  }) : assert(child != null || builder != null);

  final Widget? child;
  final Widget Function(BuildContext, bool)? builder;
  final bool enabled;

  @override
  State<KokePressScale> createState() => _KokePressScaleState();
}

class _KokePressScaleState extends State<KokePressScale> {
  bool pressed = false;

  void update(bool value) {
    if (pressed != value) setState(() => pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.enabled ? (_) => update(true) : null,
    onPointerUp: (_) => update(false),
    onPointerCancel: (_) => update(false),
    child: AnimatedScale(
      scale: pressed && widget.enabled && !KokeMotion.reduced(context)
          ? .975
          : 1,
      duration: KokeMotion.duration(context, KokeButtonFeedback.transition),
      curve: KokeMotion.enter,
      child: widget.builder?.call(context, pressed) ?? widget.child!,
    ),
  );
}

/// Fade and short upward travel for one meaningful content-state change.
class KokeStateTransition extends StatelessWidget {
  const KokeStateTransition({
    super.key,
    required this.stateKey,
    required this.child,
  });

  final Object stateKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: KokeMotion.duration(context, KokeMotion.standard),
    switchInCurve: KokeMotion.enter,
    switchOutCurve: KokeMotion.exit,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: KokeMotion.reduced(context)
          ? child
          : SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, .035),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
    ),
    child: KeyedSubtree(key: ValueKey(stateKey), child: child),
  );
}

final _modalBlur = ImageFilter.blur(sigmaX: 6, sigmaY: 6);

mixin _KokeModalBarrier<T> on ModalRoute<T> {
  bool get blurBackground => true;

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    // Covered routes keep their scrims and dismissal behavior without adding blur.
    if (!blurBackground || !isCurrent || offstage) return barrier;
    return ClipRect(child: BackdropFilter(filter: _modalBlur, child: barrier));
  }
}

class _KokeScreenRoute<T> extends RawDialogRoute<T> with _KokeModalBarrier<T> {
  _KokeScreenRoute({
    required super.pageBuilder,
    required super.transitionDuration,
    required super.transitionBuilder,
    required super.barrierDismissible,
    required this.blurBackground,
  }) : super(barrierLabel: 'Close screen');

  @override
  final bool blurBackground;
}

class _KokeDialogRoute<T> extends DialogRoute<T> with _KokeModalBarrier<T> {
  _KokeDialogRoute({
    required super.context,
    required super.builder,
    required super.themes,
    required super.barrierColor,
    required super.barrierDismissible,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
}

class _KokeSheetRoute<T> extends ModalBottomSheetRoute<T>
    with _KokeModalBarrier<T> {
  _KokeSheetRoute({
    required super.builder,
    required super.capturedThemes,
    required super.isScrollControlled,
    required super.useSafeArea,
    required super.showDragHandle,
    required super.backgroundColor,
    required super.shape,
    required super.clipBehavior,
    required super.barrierLabel,
    required super.barrierOnTapHint,
    required super.modalBarrierColor,
  });
}

Future<T?> showKokeDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push(
    _KokeDialogRoute<T>(
      context: context,
      builder: builder,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierColor: DialogTheme.of(context).barrierColor ??
          Theme.of(context).dialogTheme.barrierColor ??
          Colors.black54,
      barrierDismissible: barrierDismissible,
    ),
  );
}

Future<T?> showKokeBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
  Color? backgroundColor,
  ShapeBorder? shape,
  Clip? clipBehavior,
}) {
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    _KokeSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      backgroundColor: backgroundColor,
      shape: shape,
      clipBehavior: clipBehavior,
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(localizations.bottomSheetLabel),
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    ),
  );
}

/// Shared transition for K-OKE dialogs and full-screen modals.
Future<T?> showKokeScreen<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool barrierDismissible = false,
  bool blurBackground = true,
}) => Navigator.of(context, rootNavigator: true).push(
  _KokeScreenRoute<T>(
    barrierDismissible: barrierDismissible,
    blurBackground: blurBackground,
    transitionDuration: KokeMotion.duration(context, KokeMotion.screen),
    pageBuilder: (routeContext, _, _) => builder(routeContext),
    transitionBuilder: (routeContext, animation, _, child) => FadeTransition(
      opacity: animation,
      child: KokeMotion.reduced(routeContext)
          ? child
          : SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0, .045),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: KokeMotion.enter,
                      reverseCurve: KokeMotion.exit,
                    ),
                  ),
              child: child,
            ),
    ),
  ),
);

PageRoute<T> kokePageRoute<T>(BuildContext context, WidgetBuilder builder) =>
    PageRouteBuilder<T>(
      transitionDuration: KokeMotion.duration(context, KokeMotion.screen),
      reverseTransitionDuration: KokeMotion.duration(
        context,
        KokeMotion.screen,
      ),
      pageBuilder: (routeContext, _, _) => builder(routeContext),
      transitionsBuilder: (routeContext, animation, _, child) => FadeTransition(
        opacity: animation,
        child: KokeMotion.reduced(routeContext)
            ? child
            : SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(.06, 0),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: KokeMotion.enter,
                        reverseCurve: KokeMotion.exit,
                      ),
                    ),
                child: child,
              ),
      ),
    );
