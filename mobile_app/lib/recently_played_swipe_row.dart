import 'package:material_ui/material_ui.dart';

import 'koke_theme.dart';

/// A phone-local reveal action. A swipe never invokes [onDelete] by itself.
class RecentlyPlayedSwipeRow extends StatefulWidget {
  const RecentlyPlayedSwipeRow({
    super.key,
    required this.playbackId,
    required this.openPlaybackId,
    required this.onDelete,
    required this.child,
  });

  final String playbackId;
  final ValueNotifier<String?> openPlaybackId;
  final VoidCallback onDelete;
  final Widget child;

  @override
  State<RecentlyPlayedSwipeRow> createState() => _RecentlyPlayedSwipeRowState();
}

class _RecentlyPlayedSwipeRowState extends State<RecentlyPlayedSwipeRow> {
  static const actionWidth = 88.0;
  double offset = 0;
  double dragDistance = 0;
  bool dragging = false;

  @override
  void initState() {
    super.initState();
    widget.openPlaybackId.addListener(closeWhenAnotherOpens);
  }

  @override
  void didUpdateWidget(covariant RecentlyPlayedSwipeRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openPlaybackId != widget.openPlaybackId) {
      oldWidget.openPlaybackId.removeListener(closeWhenAnotherOpens);
      widget.openPlaybackId.addListener(closeWhenAnotherOpens);
    }
    if (oldWidget.playbackId != widget.playbackId) {
      offset = widget.openPlaybackId.value == widget.playbackId
          ? -actionWidth
          : 0;
    }
  }

  @override
  void dispose() {
    widget.openPlaybackId.removeListener(closeWhenAnotherOpens);
    super.dispose();
  }

  void closeWhenAnotherOpens() {
    if (widget.openPlaybackId.value != widget.playbackId && offset != 0) {
      setState(() {
        dragging = false;
        offset = 0;
      });
    }
  }

  void settle(double velocity) {
    final open =
        velocity < -450 ||
        (velocity <= 450 &&
            dragDistance < 20 &&
            (dragDistance < -20 || offset < -actionWidth / 2));
    setState(() {
      dragging = false;
      offset = open ? -actionWidth : 0;
    });
    widget.openPlaybackId.value = open ? widget.playbackId : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<KokeColors>() ?? KokeColors.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (offset != 0) widget.openPlaybackId.value = null;
      },
      onHorizontalDragStart: (_) {
        if (widget.openPlaybackId.value != widget.playbackId) {
          widget.openPlaybackId.value = null;
        }
        setState(() {
          dragging = true;
          dragDistance = 0;
        });
      },
      onHorizontalDragUpdate: (details) {
        setState(() {
          dragDistance += details.delta.dx;
          offset = (offset + details.delta.dx).clamp(-actionWidth, 0.0);
        });
      },
      onHorizontalDragEnd: (details) => settle(details.primaryVelocity ?? 0),
      onHorizontalDragCancel: () => settle(0),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: actionWidth,
                  height: double.infinity,
                  child: Material(
                    color: colors.error.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: Key('delete_history_${widget.playbackId}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: offset == -actionWidth ? widget.onDelete : null,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            color: colors.error,
                            size: 21,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: colors.error,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedContainer(
              duration: dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(offset, 0, 0),
              child: ColoredBox(
                color: colors.background,
                child: IgnorePointer(ignoring: offset < 0, child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
