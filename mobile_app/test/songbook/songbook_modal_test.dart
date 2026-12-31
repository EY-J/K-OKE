import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/songbook/songbook_modal.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_section.dart';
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
  testWidgets('Songbook modal fits compact phones and keyboard at 200% text', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final loader = FontLoader('Kanit');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(rootBundle.load('assets/fonts/Kanit-$weight.ttf'));
      }
      await loader.load();
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    for (final (width, height, theme) in [
      (320.0, 640.0, KokeThemes.dark),
      (360.0, 720.0, KokeThemes.light),
      (480.0, 900.0, KokeThemes.light),
      (720.0, 360.0, KokeThemes.dark),
    ]) {
      tester.view.physicalSize = Size(width, height);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: HomeScreen(openSongbookRepository: () async => _FakeSongbook()),
        ),
      );
      await tester.tap(find.text('Songbook'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('OPM'), findsOneWidget);
      expect(find.text('International'), findsOneWidget);
      expect(find.byTooltip('Close songbook'), findsOneWidget);
      final panel = find.byType(SongbookModal);
      final results = find.descendant(
        of: panel,
        matching: find.byType(CustomScrollView),
      );
      final field = find.descendant(
        of: panel,
        matching: find.byType(TextField),
      );
      final panelBounds = tester.getRect(find.byType(SongbookSection));
      final fieldBounds = tester.getRect(field);
      expect(panelBounds.width, closeTo((width - 32).clamp(0, 640), .5));
      expect(panelBounds.center.dx, closeTo(width / 2, .5));
      expect(fieldBounds.left, closeTo(panelBounds.left + 20, .5));
      expect(fieldBounds.right, closeTo(panelBounds.right - 20, .5));
      final close = tester.getRect(find.byTooltip('Close songbook'));
      expect(close.right, lessThanOrEqualTo(fieldBounds.right + .5));

      for (final text in [
        'Songbook',
        'All',
        'OPM',
        'International',
        'Search title, artist or number',
      ]) {
        final label = find.descendant(of: panel, matching: find.text(text));
        final labelBounds = tester.getRect(label);
        expect(labelBounds.left, greaterThanOrEqualTo(fieldBounds.left - .5));
        expect(labelBounds.right, lessThanOrEqualTo(fieldBounds.right + .5));
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
          reason: '$text at $width dp',
        );
      }

      if (width == 320) {
        await tester.ensureVisible(field);
        await tester.showKeyboard(field);
        tester.view.viewInsets = const FakeViewPadding(bottom: 220);
        await tester.pumpAndSettle();
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        expect(field.hitTestable(), findsOneWidget);
        expect(tester.getSize(results).height, greaterThan(0));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
      await tester.scrollUntilVisible(
        find.text('Song 00'),
        150,
        scrollable: find
            .descendant(of: results, matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Search karaoke for Song 00'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SongbookModal), findsNothing);
    }
  });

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
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fake = _FakeSongbook();
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(openSongbookRepository: () async => fake)),
      );
      final home = tester.state(find.byType(HomeScreen));
      expect(find.text('Songbook'), findsOneWidget);
      expect(find.byType(SongbookModal), findsNothing);

      await tester.tap(find.text('Songbook'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SongbookModal), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SongbookModal),
          matching: find.text('Songbook'),
        ),
        findsOneWidget,
      );
      final modal = find.byType(SongbookModal);
      final route = ModalRoute.of(tester.element(modal))!;
      expect(route.opaque, isFalse);
      expect(route.barrierDismissible, isFalse);
      final bounds = tester.getRect(find.byType(SongbookSection));
      expect(bounds.left, closeTo(16, .5));
      expect(bounds.right, closeTo(374, .5));
      expect(bounds.top, closeTo(12, .5));
      expect(bounds.bottom, closeTo(832, .5));

      final field = find.descendant(
        of: modal,
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '0000');
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, '0000');
      await tester.tap(find.byTooltip('Close songbook'));
      await tester.pumpAndSettle();
      expect(modal, findsNothing);
      expect(tester.state(find.byType(HomeScreen)), same(home));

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
      final modal = find.byType(SongbookModal);
      final field = find.descendant(
        of: modal,
        matching: find.byType(TextField),
      );
      final header = find.byTooltip('Close songbook');
      final fieldBounds = tester.getRect(field);
      final headerBounds = tester.getRect(header);
      expect(position.pixels, 0);
      await tester.scrollUntilVisible(
        find.text('Song 49'),
        400,
        scrollable: modalScroll,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(position.pixels, greaterThan(0));

      expect(tester.getRect(field), fieldBounds);
      expect(tester.getRect(header), headerBounds);
      await tester.enterText(field, '0000');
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
