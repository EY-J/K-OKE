import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';

/// Animates authoritative list changes by occurrence ID, never by media ID.
/// The caller supplies already-ordered TV state; this widget does not mutate it.
class KokeAnimatedItems<T> extends StatefulWidget {
  const KokeAnimatedItems({
    super.key,
    required this.items,
    required this.idOf,
    required this.itemBuilder,
  });

  final List<T> items;
  final String Function(T) idOf;
  final Widget Function(BuildContext, T) itemBuilder;

  @override
  State<KokeAnimatedItems<T>> createState() => _KokeAnimatedItemsState<T>();
}

class _KokeAnimatedItemsState<T> extends State<KokeAnimatedItems<T>> {
  final listKey = GlobalKey<SliverAnimatedListState>();
  late final List<T> shown = List<T>.of(widget.items);

  @override
  void didUpdateWidget(covariant KokeAnimatedItems<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final desired = widget.items;
    assert(desired.map(widget.idOf).toSet().length == desired.length);
    final desiredIds = desired.map(widget.idOf).toSet();
    final duration = KokeMotion.duration(context, KokeMotion.medium);
    for (var index = shown.length - 1; index >= 0; index--) {
      if (!desiredIds.contains(widget.idOf(shown[index]))) {
        _removeAt(index, duration);
      }
    }
    for (var index = 0; index < desired.length; index++) {
      final wanted = desired[index];
      final wantedId = widget.idOf(wanted);
      if (index < shown.length && widget.idOf(shown[index]) == wantedId) {
        shown[index] = wanted;
        continue;
      }
      final previous = shown.indexWhere(
        (item) => widget.idOf(item) == wantedId,
      );
      if (previous >= 0) _removeAt(previous, duration);
      shown.insert(index, wanted);
      listKey.currentState?.insertItem(index, duration: duration);
    }
  }

  void _removeAt(int index, Duration duration) {
    final removed = shown.removeAt(index);
    listKey.currentState?.removeItem(
      index,
      (context, animation) => SizeTransition(
        sizeFactor: animation,
        child: FadeTransition(
          opacity: animation,
          child: widget.itemBuilder(context, removed),
        ),
      ),
      duration: duration,
    );
  }

  @override
  Widget build(BuildContext context) => SliverAnimatedList(
    key: listKey,
    initialItemCount: shown.length,
    itemBuilder: (context, index, animation) => SizeTransition(
      sizeFactor: animation,
      child: FadeTransition(
        opacity: animation,
        child: widget.itemBuilder(context, shown[index]),
      ),
    ),
  );
}
