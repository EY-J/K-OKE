import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/recently_played_swipe_row.dart';

void main() {
  testWidgets(
    'left reveals Delete; right and outside tap close without deletion',
    (tester) async {
      final open = ValueNotifier<String?>(null);
      addTearDown(open.dispose);
      var deletes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => open.value = null,
              child: Column(
                children: [
                  RecentlyPlayedSwipeRow(
                    key: const Key('first_history_row'),
                    playbackId: 'p1',
                    openPlaybackId: open,
                    onDelete: () => deletes++,
                    child: const ListTile(title: Text('First song')),
                  ),
                  RecentlyPlayedSwipeRow(
                    key: const Key('second_history_row'),
                    playbackId: 'p2',
                    openPlaybackId: open,
                    onDelete: () => deletes++,
                    child: const ListTile(title: Text('Second song')),
                  ),
                  const Expanded(child: Center(child: Text('Elsewhere'))),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.drag(
        find.byKey(const Key('first_history_row')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(open.value, 'p1');
      expect(deletes, 0);
      await tester.drag(
        find.byKey(const Key('first_history_row')),
        const Offset(120, 0),
      );
      await tester.pumpAndSettle();
      expect(open.value, isNull);
      expect(deletes, 0);

      await tester.drag(
        find.byKey(const Key('first_history_row')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('second_history_row')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(open.value, 'p2');
      await tester.tap(find.text('Elsewhere'));
      await tester.pumpAndSettle();
      expect(open.value, isNull);
      expect(deletes, 0);
    },
  );

  testWidgets('Delete requires a tap and original row controls remain usable', (
    tester,
  ) async {
    final open = ValueNotifier<String?>(null);
    addTearDown(open.dispose);
    var deletes = 0;
    var favoriteTaps = 0;
    var queueTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecentlyPlayedSwipeRow(
            playbackId: 'p1',
            openPlaybackId: open,
            onDelete: () => deletes++,
            child: ListTile(
              title: const Text('First song'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Save to Favorites',
                    onPressed: () => favoriteTaps++,
                    icon: const Icon(Icons.favorite_border),
                  ),
                  IconButton(
                    tooltip: 'Add to queue',
                    onPressed: () => queueTaps++,
                    icon: const Icon(Icons.queue_music),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Save to Favorites'));
    await tester.tap(find.byTooltip('Add to queue'));
    expect((favoriteTaps, queueTaps), (1, 1));

    await tester.drag(find.text('First song'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(deletes, 0);
    await tester.tap(find.byKey(const Key('delete_history_p1')));
    await tester.pumpAndSettle();
    expect(deletes, 1);
  });

  testWidgets('screen reader can reveal Delete without deleting a song', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final open = ValueNotifier<String?>(null);
    addTearDown(open.dispose);
    var deletes = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentlyPlayedSwipeRow(
              playbackId: 'accessible',
              openPlaybackId: open,
              onDelete: () => deletes++,
              child: const ListTile(title: Text('First song')),
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Delete'), findsNothing);
      final row = tester.getSemantics(find.byType(RecentlyPlayedSwipeRow));
      const reveal = CustomSemanticsAction(label: 'Show Delete action');
      row.owner!.performAction(
        row.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(reveal),
      );
      await tester.pumpAndSettle();
      expect(open.value, 'accessible');
      expect(deletes, 0);
      expect(find.bySemanticsLabel('Delete'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delete_history_accessible')));
      expect(deletes, 1);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('revealing Delete keeps row height on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final open = ValueNotifier<String?>(null);
    addTearDown(open.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecentlyPlayedSwipeRow(
            key: const Key('narrow_history_row'),
            playbackId: 'narrow',
            openPlaybackId: open,
            onDelete: () {},
            child: const ListTile(
              title: Text('A long recently played title on a narrow phone'),
              subtitle: Text('Artist · 2026-12-09'),
              trailing: Icon(Icons.queue_music),
            ),
          ),
        ),
      ),
    );
    final before = tester.getSize(find.byKey(const Key('narrow_history_row')));
    await tester.drag(
      find.byKey(const Key('narrow_history_row')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    final after = tester.getSize(find.byKey(const Key('narrow_history_row')));
    expect(after.height, before.height);
    expect(open.value, 'narrow');
    expect(tester.takeException(), isNull);
  });
}
