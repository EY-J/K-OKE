import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/songbook/songbook_modal.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_song_row.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSongbook implements SongbookReader {
  final opm = List<SongbookEntry>.generate(
    50,
    (index) => SongbookEntry(
      id: 'opm-$index',
      originalNumber: index.toString().padLeft(4, '0'),
      title: 'Song ${index.toString().padLeft(2, '0')}',
      artist: 'Artist ${index.toString().padLeft(2, '0')}',
      category: 'OPM',
      sourcePage: 1,
    ),
  );

  @override
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter = '',
    String query = '',
    int page = 0,
  }) async {
    if (category == 'International' || page > 0) return const [];
    return opm
        .where(
          (entry) =>
              (letter.isEmpty || entry.title.startsWith(letter)) &&
              (query.isEmpty ||
                  '${entry.title} ${entry.artist} ${entry.originalNumber}'
                      .toLowerCase()
                      .contains(query.toLowerCase())),
        )
        .toList();
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets(
    'Songbook filters and rows fit compact and wide phones at 150% text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final (width, height) in [
        (320.0, 640.0),
        (480.0, 900.0),
        (640.0, 360.0),
      ]) {
        tester.view.physicalSize = Size(width, height);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: HomeScreen(
                openSongbookRepository: () async => _FakeSongbook(),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Songbook'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('All'), findsOneWidget);
        expect(find.text('OPM'), findsOneWidget);
        expect(find.text('International'), findsOneWidget);
        expect(find.byTooltip('Close songbook'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Song 00'),
          150,
          scrollable: find
              .descendant(
                of: find.byType(SongbookModal),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Search karaoke for Song 00'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SongbookModal), findsNothing);
      }
    },
  );

  testWidgets('Songbook page builds only visible rows', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = _FakeSongbook();
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(openSongbookRepository: () async => fake)),
    );
    await tester.tap(find.text('Songbook'));
    await tester.pumpAndSettle();
    final built = find
        .byType(SongbookSongRow, skipOffstage: false)
        .evaluate()
        .length;
    expect(built, lessThan(50));
    expect(built, greaterThan(0));
    // ignore: avoid_print
    print('SONGBOOK_ROWS_OPTIMIZED built=$built page_size=50');
  });
  testWidgets(
    'main screen shows one Songbook button and modal closes by X and Back',
    (tester) async {
      final fake = _FakeSongbook();
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(openSongbookRepository: () async => fake)),
      );
      expect(find.text('Songbook'), findsOneWidget);
      expect(find.byType(SongbookModal), findsNothing);
      expect(find.text('SONGBOOK'), findsNothing);

      await tester.tap(find.text('Songbook'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SongbookModal), findsOneWidget);
      expect(find.text('SONGBOOK'), findsOneWidget);
      await tester.tap(find.byTooltip('Close songbook'));
      await tester.pumpAndSettle();
      expect(find.byType(SongbookModal), findsNothing);

      await tester.tap(find.text('Songbook'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SongbookModal), findsNothing);
      expect(find.text('Songbook'), findsOneWidget);
    },
  );

  testWidgets(
    'modal scrolls 50 rows and song selection launches existing search',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fake = _FakeSongbook();
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(openSongbookRepository: () async => fake)),
      );
      await tester.tap(find.text('Songbook'));
      await tester.pumpAndSettle();

      final modalList = find.descendant(
        of: find.byType(SongbookModal),
        matching: find.byType(CustomScrollView),
      );
      expect(modalList, findsOneWidget);
      final modalScroll = find
          .descendant(of: modalList, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(modalScroll).position;
      expect(position.pixels, 0);
      await tester.scrollUntilVisible(
        find.text('Song 49'),
        400,
        scrollable: modalScroll,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(position.pixels, greaterThan(0));

      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '0000');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Song 00'));
      await tester.tap(find.byTooltip('Search karaoke for Song 00'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SongbookModal), findsNothing);
      final directSearch = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(directSearch.controller?.text, 'Song 00 Artist 00');
      expect(find.byKey(const Key('floating_search_field')), findsOneWidget);
    },
  );
}
