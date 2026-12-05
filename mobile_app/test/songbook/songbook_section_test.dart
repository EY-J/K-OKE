import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_section.dart';
import 'package:koke_mobile/songbook/songbook_song_row.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:material_ui/material_ui.dart';

const _longTitle =
    'A Very Long Karaoke Song Title That Must Wrap on a Small Phone Screen';

class _FakeSongbook implements SongbookReader {
  static const songs = <SongbookEntry>[
    SongbookEntry(
      id: 'opm',
      originalNumber: '3057',
      title: 'Ang Huling El Bimbo',
      artist: 'Eraser Heads',
      category: 'OPM',
      sourcePage: 4,
    ),
    SongbookEntry(
      id: 'international',
      originalNumber: '0079',
      title: 'Zombie',
      artist: 'Cranberries',
      category: 'International',
      sourcePage: 78,
    ),
    SongbookEntry(
      id: 'regional',
      originalNumber: '44001',
      title: 'Regional Test Song',
      artist: 'Visayan Song',
      category: 'Visayan',
      sourcePage: 35,
    ),
    SongbookEntry(
      id: 'long',
      originalNumber: '9999',
      title: _longTitle,
      artist: 'A Performer With a Long Name That Also Needs to Wrap',
      category: 'OPM',
      sourcePage: 20,
      sourceNumbers: ['9999', '1111'],
    ),
  ];

  @override
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter = '',
    String query = '',
    int page = 0,
  }) async {
    if (page > 0) return const [];
    return songs.where((entry) {
      if (category != 'All' && entry.category != category) return false;
      if (letter.isNotEmpty && !entry.title.startsWith(letter)) return false;
      return query.isEmpty ||
          '${entry.title} ${entry.artist} ${entry.originalNumber}'
              .toLowerCase()
              .contains(query.toLowerCase());
    }).toList();
  }

  @override
  Future<void> close() async {}
}

Future<void> _pumpSection(
  WidgetTester tester,
  ValueChanged<SongbookEntry> onSelect, {
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SongbookSection(
            openRepository: () async => _FakeSongbook(),
            onSelect: onSelect,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openLetterSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('songbook-letter-filter')));
  await tester.pumpAndSettle();
  expect(find.text('Choose a letter'), findsOneWidget);
}

void main() {
  testWidgets('pending Songbook page shows skeleton then real rows', (tester) async {
    final pending = Completer<SongbookReader>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SongbookSection(
      onSelect: (_) {}, lazyRows: true, openRepository: () => pending.future))));
    await tester.pump();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNWidgets(5));
    pending.complete(_FakeSongbook());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNothing);
    expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
  });

  testWidgets(
    'reference categories, local search and first-letter sheet combine',
    (tester) async {
      SongbookEntry? chosen;
      await _pumpSection(tester, (entry) => chosen = entry);

      expect(find.text('SONGBOOK'), findsOneWidget);
      expect(
        find.text('Platinum Karaoke Volume 59 · Offline numbered index'),
        findsNothing,
      );
      expect(find.text('FILTER BY FIRST LETTER'), findsOneWidget);
      expect(find.text('All letters'), findsOneWidget);
      expect(find.text('SONG RESULTS'), findsOneWidget);
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.byType(SongbookSongRow), findsNWidgets(4));
      expect(find.byTooltip('Search karaoke for Zombie'), findsOneWidget);
      expect(
        find.text('Regional Test Song'),
        findsOneWidget,
      ); // All includes every category.
      expect(
        tester.widget<Text>(find.text('All')).style?.fontWeight,
        FontWeight.w700,
      );

      await tester.tap(find.byKey(const Key('songbook-category-opm')));
      await tester.pumpAndSettle();
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.text('Zombie'), findsNothing);
      expect(find.text('Regional Test Song'), findsNothing);
      expect(
        tester.widget<Text>(find.text('OPM')).style?.fontWeight,
        FontWeight.w700,
      );

      await tester.tap(find.byKey(const Key('songbook-letter-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('songbook-letter-A')));
      await tester.pumpAndSettle();
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.text('All letters'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Huling');
      await tester.pumpAndSettle();
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.text(_longTitle), findsNothing);
      expect(find.text('3057'), findsOneWidget);
      expect(find.text('Eraser Heads'), findsOneWidget);
      await tester.tap(
        find.byTooltip('Search karaoke for Ang Huling El Bimbo'),
      );
      expect(chosen?.originalNumber, '3057');

      await tester.tap(
        find.byKey(const Key('songbook-category-international')),
      );
      await tester.pumpAndSettle();
      expect(find.text('No songs match this search.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Zombie');
      await tester.pumpAndSettle();
      expect(
        find.text('No songs match this search.'),
        findsOneWidget,
      ); // A + International.
      await tester.tap(find.byKey(const Key('songbook-letter-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('songbook-letter-all')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Search karaoke for Zombie'), findsOneWidget);
    },
  );

  testWidgets(
    'premium rows wrap beside a round search action on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final selected = <SongbookEntry>[];
      await _pumpSection(tester, selected.add);
      final all = tester.getRect(
        find.byKey(const Key('songbook-category-all')),
      );
      final opm = tester.getRect(
        find.byKey(const Key('songbook-category-opm')),
      );
      final international = tester.getRect(
        find.byKey(const Key('songbook-category-international')),
      );
      expect((all.width - opm.width).abs(), lessThan(1));
      expect((opm.width - international.width).abs(), lessThan(1));
      expect(all.top, opm.top);
      expect(opm.top, international.top);
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(260));
      await tester.ensureVisible(find.text(_longTitle));
      await tester.pumpAndSettle();
      final badge = find.byKey(const Key('songbook-number-long'));
      final search = find.byKey(const Key('songbook-search-long'));
      final titleRect = tester.getRect(find.text(_longTitle));
      final artistRect = tester.getRect(
        find.text('A Performer With a Long Name That Also Needs to Wrap'),
      );
      final searchRect = tester.getRect(search);
      expect(tester.getRect(badge).right, lessThan(titleRect.left));
      expect(titleRect.right, lessThan(searchRect.left));
      expect(artistRect.right, lessThan(searchRect.left));
      expect(tester.getSize(find.text(_longTitle)).height, greaterThan(20));
      expect(find.text('Also #1111'), findsOneWidget);
      final badgeWidget = tester.widget<Container>(badge);
      expect(
        (badgeWidget.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(10),
      );
      expect(
        tester.widget<Text>(find.text('9999')).style!.color,
        KokeColors.dark.songNumber,
      );
      final surface = tester.widget<Material>(
        find.byKey(const Key('songbook-search-surface-long')),
      );
      expect(surface.shape, isA<CircleBorder>());
      expect(surface.elevation, greaterThan(0));
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: search,
                matching: find.byIcon(Icons.search_rounded),
              ),
            )
            .color,
        KokeColors.dark.cyan,
      );
      await tester.tap(search);
      expect(selected.map((entry) => entry.id), ['long']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('alphabet sheet uses a visible ordered grid at phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
      tester.view.physicalSize = Size(width, 640);
      await _pumpSection(tester, (_) {}, theme: KokeThemes.dark);
      expect(find.text('FILTER BY FIRST LETTER'), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
      await _openLetterSheet(tester);
      final grid = tester.widget<GridView>(
        find.byKey(const Key('songbook-alphabet-grid')),
      );
      final columns = width < 360 ? 5 : 6;
      expect(
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        columns,
      );
      Rect? previous;
      for (var index = 0; index < 26; index++) {
        final letter = String.fromCharCode(65 + index);
        final rect = tester.getRect(find.byKey(Key('songbook-letter-$letter')));
        expect(rect.width, greaterThanOrEqualTo(44));
        expect(rect.height, 46);
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(width - 16));
        expect(rect.bottom, lessThanOrEqualTo(640));
        if (previous != null) {
          if (index % columns == 0) {
            expect(rect.top, greaterThan(previous.top));
          } else {
            expect(rect.left, greaterThan(previous.left));
          }
        }
        previous = rect;
      }
      expect(tester.takeException(), isNull, reason: '$width px');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('selection, dismissal, and both themes preserve the filter', (
    tester,
  ) async {
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      await _pumpSection(tester, (_) {}, theme: theme);
      await _openLetterSheet(tester);
      final palette = theme.extension<KokeColors>()!;
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
        palette.elevated,
      );
      final all = tester.widget<AnimatedContainer>(
        find.byKey(const Key('songbook-letter-all')),
      );
      expect(
        (all.decoration! as BoxDecoration).color,
        palette.cyan.withValues(alpha: .14),
      );
      await tester.tap(find.byKey(const Key('songbook-letter-Z')));
      await tester.pumpAndSettle();
      expect(find.text('Choose a letter'), findsNothing);
      expect(find.text('Zombie'), findsOneWidget);
      await _openLetterSheet(tester);
      final z = tester.widget<AnimatedContainer>(
        find.byKey(const Key('songbook-letter-Z')),
      );
      expect(
        (z.decoration! as BoxDecoration).color,
        palette.cyan.withValues(alpha: .14),
      );
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.text('Choose a letter'), findsNothing);
      expect(find.text('Zombie'), findsOneWidget);
      await _openLetterSheet(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Zombie'), findsOneWidget);
      await _openLetterSheet(tester);
      await tester.tap(find.byKey(const Key('songbook-letter-all')));
      await tester.pumpAndSettle();
      expect(find.text('All letters'), findsOneWidget);
      expect(find.byType(SongbookSongRow), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'whole category chip shows the active theme color at phone widths',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      BoxDecoration chipDecoration(String value) {
        final chip = find.byKey(
          Key('songbook-category-${value.toLowerCase()}'),
        );
        return tester
                .widget<AnimatedContainer>(
                  find
                      .ancestor(
                        of: chip,
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
      }

      for (final theme in [KokeThemes.dark, KokeThemes.light]) {
        final palette = theme.extension<KokeColors>()!;
        for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
          tester.view.physicalSize = Size(width, 700);
          await tester.pumpWidget(const SizedBox.shrink());
          await _pumpSection(tester, (_) {}, theme: theme);
          final all = find.byKey(const Key('songbook-category-all'));
          final opm = find.byKey(const Key('songbook-category-opm'));
          final international = find.byKey(
            const Key('songbook-category-international'),
          );
          final allRect = tester.getRect(all);
          final opmRect = tester.getRect(opm);
          final internationalRect = tester.getRect(international);
          expect((allRect.width - opmRect.width).abs(), lessThan(1));
          expect((opmRect.width - internationalRect.width).abs(), lessThan(1));
          expect(allRect.height, greaterThanOrEqualTo(48));
          expect(allRect.top, opmRect.top);
          expect(opmRect.top, internationalRect.top);
          expect(chipDecoration('all').color, palette.primaryAction);
          expect(
            chipDecoration('all').border!.top.color,
            palette.primaryAction,
          );
          expect(
            tester.widget<Text>(find.text('All')).style!.color,
            palette.onAccent,
          );
          expect(chipDecoration('opm').color, palette.surfaceAlt);
          expect(chipDecoration('opm').border!.top.color, palette.border);
          expect(
            tester.widget<Text>(find.text('OPM')).style!.color,
            palette.muted,
          );
          expect(chipDecoration('international').color, palette.surfaceAlt);

          // Tap blank space near the edge, outside the centered label.
          await tester.tapAt(Offset(opmRect.right - 5, opmRect.center.dy));
          await tester.pumpAndSettle();
          expect(chipDecoration('opm').color, palette.primaryAction);
          expect(chipDecoration('all').color, palette.surfaceAlt);
          expect(find.text('Zombie'), findsNothing);
          expect(find.text('Ang Huling El Bimbo'), findsOneWidget);

          await tester.tapAt(
            Offset(internationalRect.right - 5, internationalRect.center.dy),
          );
          await tester.pumpAndSettle();
          expect(chipDecoration('international').color, palette.primaryAction);
          expect(chipDecoration('opm').color, palette.surfaceAlt);
          expect(find.text('Zombie'), findsOneWidget);
          expect(find.text('Ang Huling El Bimbo'), findsNothing);
          expect(tester.takeException(), isNull, reason: '$width px');
        }
      }
    },
  );

  testWidgets('category press feedback covers the chip surface', (
    tester,
  ) async {
    await _pumpSection(tester, (_) {}, theme: KokeThemes.dark);
    final chip = find.byKey(const Key('songbook-category-opm'));
    final rect = tester.getRect(chip);
    final scale = find
        .ancestor(of: chip, matching: find.byType(AnimatedScale))
        .first;
    final gesture = await tester.startGesture(
      Offset(rect.right - 5, rect.center.dy),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(scale).scale, .975);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(scale).scale, 1);
    expect(find.text('Zombie'), findsNothing);
  });
  testWidgets(
    'light selected category has a strong blue fill and readable label',
    (tester) async {
      await _pumpSection(tester, (_) {}, theme: KokeThemes.light);
      final category = find.byKey(const Key('songbook-category-all'));
      final container = tester.widget<AnimatedContainer>(
        find
            .ancestor(of: category, matching: find.byType(AnimatedContainer))
            .first,
      );
      expect(
        (container.decoration! as BoxDecoration).color,
        KokeColors.light.selected,
      );
      expect(KokeColors.light.selected, KokeColors.light.primaryAction);
      expect(
        tester.widget<Text>(find.text('All')).style!.color,
        KokeColors.light.onAccent,
      );
    },
  );

  testWidgets('chevron tile opens one sheet and matches both themes', (
    tester,
  ) async {
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      await _pumpSection(tester, (_) {}, theme: theme);
      final tile = find.byKey(const Key('songbook-letter-chevron-tile'));
      final isLight = theme == KokeThemes.light;
      final animated = tester.widget<AnimatedContainer>(tile);
      final decoration = animated.decoration! as BoxDecoration;
      expect(tester.getSize(tile), const Size(38, 38));
      expect(decoration.borderRadius, BorderRadius.circular(11));
      expect(
        decoration.color,
        isLight
            ? KokeColors.light.letterFilterTile
            : KokeColors.dark.letterFilterTile,
      );
      expect(
        decoration.border!.top.color,
        isLight
            ? KokeColors.light.letterFilterBorder
            : KokeColors.dark.letterFilterBorder,
      );
      expect(
        tester
            .widget<Icon>(find.byIcon(Icons.keyboard_arrow_down_rounded))
            .color,
        isLight
            ? KokeColors.light.letterFilterIcon
            : KokeColors.dark.letterFilterIcon,
      );

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Choose a letter'), findsOneWidget);
      expect(
        tester
            .widget<AnimatedRotation>(
              find.byKey(const Key('songbook-letter-chevron-rotation')),
            )
            .turns,
        .5,
      );
      await tester.tap(find.byKey(const Key('songbook-letter-Z')));
      await tester.pumpAndSettle();
      expect(find.text('Choose a letter'), findsNothing);
      expect(find.text('Z'), findsOneWidget);
      expect(find.text('Zombie'), findsOneWidget);

      await tester.tap(find.byKey(const Key('songbook-letter-filter')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Z'), findsOneWidget);
      expect(find.text('Choose a letter'), findsNothing);
    }
  });

  testWidgets('filter press feedback and chevron fit phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
      tester.view.physicalSize = Size(width, 640);
      await _pumpSection(tester, (_) {}, theme: KokeThemes.dark);
      final filter = find.byKey(const Key('songbook-letter-filter'));
      final tile = find.byKey(const Key('songbook-letter-chevron-tile'));
      final fieldRect = tester.getRect(filter);
      final tileRect = tester.getRect(tile);
      expect(tileRect.right, lessThan(fieldRect.right));
      expect(tileRect.left, greaterThan(fieldRect.left + 48));
      expect(tileRect.center.dy, closeTo(fieldRect.bottom - 32, 12));
      expect(tester.takeException(), isNull, reason: '$width px');

      final press = find.ancestor(
        of: filter,
        matching: find.byType(KokePressScale),
      );
      final gesture = await tester.startGesture(
        fieldRect.centerLeft + const Offset(40, 0),
      );
      await tester.pump(const Duration(milliseconds: 130));
      expect(
        tester
            .widget<AnimatedScale>(
              find.descendant(of: press, matching: find.byType(AnimatedScale)),
            )
            .scale,
        lessThan(1),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('short phone can scroll the sheet to its last letters', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _pumpSection(tester, (_) {}, theme: KokeThemes.light);
    await _openLetterSheet(tester);
    final z = find.byKey(const Key('songbook-letter-Z'));
    await tester.ensureVisible(z);
    await tester.pumpAndSettle();
    expect(tester.getRect(z).bottom, lessThanOrEqualTo(480));
    await tester.tap(z);
    await tester.pumpAndSettle();
    expect(find.text('Zombie'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
