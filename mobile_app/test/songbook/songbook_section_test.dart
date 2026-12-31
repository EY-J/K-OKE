import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_section.dart';
import 'package:koke_mobile/songbook/songbook_song_row.dart';
import 'package:koke_mobile/koke_theme.dart';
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
      originalNumber: '100000',
      title: _longTitle,
      artist: 'A Performer With a Long Name That Also Needs to Wrap',
      category: 'OPM',
      sourcePage: 20,
      sourceNumbers: ['100000', '1111'],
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
  testWidgets('pending Songbook page shows skeleton then real rows', (
    tester,
  ) async {
    final pending = Completer<SongbookReader>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SongbookSection(
            onSelect: (_) {},
            lazyRows: true,
            openRepository: () => pending.future,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const Key('koke_skeleton_songbook_row')),
      findsNWidgets(5),
    );
    pending.complete(_FakeSongbook());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_songbook_row')), findsNothing);
    expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
  });

  testWidgets(
    'reference categories, local search and first-letter sheet combine',
    (tester) async {
      SongbookEntry? chosen;
      await _pumpSection(tester, (entry) => chosen = entry);

      expect(find.text('Songbook'), findsOneWidget);
      expect(
        find.text('Platinum Karaoke Volume 59 · Offline numbered index'),
        findsNothing,
      );
      expect(find.text('FILTER BY FIRST LETTER'), findsNothing);
      expect(find.text('All letters'), findsOneWidget);
      expect(find.text('Songs'), findsOneWidget);
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.byType(SongbookSongRow), findsNWidgets(4));
      expect(find.byTooltip('Search karaoke for Zombie'), findsOneWidget);
      expect(
        find.text('Regional Test Song'),
        findsOneWidget,
      ); // All includes every category.
      expect(
        tester.widget<Text>(find.text('All')).style?.fontWeight,
        FontWeight.w600,
      );

      final semantics = tester.ensureSemantics();
      await tester.pump();
      final opmCategory = find.byKey(const Key('songbook-category-opm'));
      expect(
        tester.getSemantics(opmCategory),
        isSemantics(
          label: 'OPM',
          isButton: true,
          isSelected: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(opmCategory);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(opmCategory),
        isSemantics(
          label: 'OPM',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
      expect(find.text('Ang Huling El Bimbo'), findsOneWidget);
      expect(find.text('Zombie'), findsNothing);
      expect(find.text('Regional Test Song'), findsNothing);
      expect(
        tester.widget<Text>(find.text('OPM')).style?.fontWeight,
        FontWeight.w600,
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

  testWidgets('plain rows wrap above a standalone search action at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selected = <SongbookEntry>[];
    await _pumpSection(tester, selected.add, theme: KokeThemes.dark);
    final all = tester.getRect(find.byKey(const Key('songbook-category-all')));
    final opm = tester.getRect(find.byKey(const Key('songbook-category-opm')));
    final international = tester.getRect(
      find.byKey(const Key('songbook-category-international')),
    );
    for (final chip in [all, opm, international]) {
      expect(chip.width, greaterThanOrEqualTo(48));
      expect(chip.height, greaterThanOrEqualTo(48));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(320));
    }
    expect(all.top, opm.top);
    expect(international.top, opm.top);
    expect(international.height, opm.height);
    expect(
      find.ancestor(
        of: find.text('International'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );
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
    final badgeRect = tester.getRect(badge);
    final numberRect = tester.getRect(find.text('100000'));
    expect(numberRect.left - badgeRect.left, 12);
    expect(numberRect.right, lessThanOrEqualTo(badgeRect.right + .1));
    expect(titleRect.left - badgeRect.left, 64);
    expect(artistRect.left, titleRect.left);
    expect(titleRect.width, greaterThan(180));
    expect(artistRect.bottom, lessThan(searchRect.top));
    expect(titleRect.right, lessThanOrEqualTo(searchRect.right + .5));
    expect(tester.getSize(find.text(_longTitle)).height, greaterThan(20));
    final titleStyle = tester.widget<Text>(find.text(_longTitle)).style!;
    final artistStyle = tester
        .widget<Text>(
          find.text('A Performer With a Long Name That Also Needs to Wrap'),
        )
        .style!;
    final numberStyle = tester.widget<Text>(find.text('100000')).style!;
    expect(titleStyle.fontSize, 16);
    expect(titleStyle.fontWeight, FontWeight.w600);
    expect(artistStyle.fontSize, 15);
    expect(artistStyle.fontWeight, FontWeight.w400);
    expect(numberStyle.fontSize, 12);
    expect(numberStyle.fontWeight, FontWeight.w500);
    expect(artistRect.top - titleRect.bottom, closeTo(4, .01));
    expect(find.text('Also #1111'), findsOneWidget);
    final badgeWidget = tester.widget<Container>(badge);
    expect(badgeWidget.decoration, isNull);
    expect(
      tester.widget<Text>(find.text('100000')).style!.color,
      KokeColors.dark.songNumber,
    );
    expect(find.byKey(const Key('songbook-search-surface-long')), findsNothing);
    expect(tester.getSize(search), const Size(48, 48));
    final glyph = tester.widget<FaIcon>(
      find.descendant(
        of: search,
        matching: find.byIcon(FontAwesomeIcons.magnifyingGlass.data),
      ),
    );
    expect(glyph.color, KokeColors.dark.cyan);
    expect(glyph.size, 21);
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.tap(search);
    expect(selected.map((entry) => entry.id), ['long']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('alphabet sheet uses a visible ordered grid at phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
      tester.view.physicalSize = Size(width, 640);
      await _pumpSection(tester, (_) {}, theme: KokeThemes.dark);
      expect(find.text('FILTER BY FIRST LETTER'), findsNothing);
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
        expect(rect.height, 48);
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

  testWidgets('equal-width category tabs underline selection in both themes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final all = find.byKey(const Key('songbook-category-all'));
    final opm = find.byKey(const Key('songbook-category-opm'));
    final international = find.byKey(
      const Key('songbook-category-international'),
    );

    BoxDecoration decoration(Finder tab) =>
        tester
                .widget<AnimatedContainer>(
                  find
                      .ancestor(
                        of: tab,
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;

    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      final palette = theme.extension<KokeColors>()!;
      for (final width in [320.0, 393.0]) {
        tester.view.physicalSize = Size(width, 700);
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpSection(tester, (_) {}, theme: theme);
        final allRect = tester.getRect(all);
        final opmRect = tester.getRect(opm);
        final internationalRect = tester.getRect(international);
        expect(opmRect.width, closeTo(allRect.width, .01));
        expect(internationalRect.width, closeTo(allRect.width, .01));
        expect(opmRect.height, allRect.height);
        expect(internationalRect.height, allRect.height);
        expect(allRect.height, greaterThanOrEqualTo(48));
        expect(allRect.top, internationalRect.top);
        expect(decoration(all).color, isNull);
        expect(decoration(all).border!.bottom.color, palette.cyan);
        expect(decoration(opm).border!.bottom.color, Colors.transparent);
        expect(
          tester.widget<Text>(find.text('All')).style!.color,
          palette.cyan,
        );
        expect(
          tester.widget<Text>(find.text('OPM')).style!.color,
          palette.muted,
        );
        expect(
          tester.widget<InkWell>(opm).overlayColor?.resolve({
            WidgetState.pressed,
          }),
          isNotNull,
        );

        await tester.tapAt(Offset(opmRect.right - 5, opmRect.center.dy));
        await tester.pumpAndSettle();
        expect(decoration(opm).border!.bottom.color, palette.cyan);
        expect(decoration(all).border!.bottom.color, Colors.transparent);
        expect(find.text('Zombie'), findsNothing);
        expect(find.text('Ang Huling El Bimbo'), findsOneWidget);

        await tester.tap(international);
        await tester.pumpAndSettle();
        expect(decoration(international).border!.bottom.color, palette.cyan);
        expect(find.text('Zombie'), findsOneWidget);
        expect(find.text('Ang Huling El Bimbo'), findsNothing);
        expect(tester.takeException(), isNull, reason: '$width px');
      }
    }
  });

  testWidgets('compact letter dropdown stays aligned and opens the sheet', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final (theme, width) in [
      (KokeThemes.dark, 320.0),
      (KokeThemes.light, 393.0),
    ]) {
      final palette = theme.extension<KokeColors>()!;
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpSection(tester, (_) {}, theme: theme);
      final trigger = find.byKey(const Key('songbook-letter-filter'));
      final arrow = find.descendant(
        of: trigger,
        matching: find.byIcon(FontAwesomeIcons.chevronDown.data),
      );
      final heading = tester.getRect(find.text('Songs'));
      final filter = tester.getRect(trigger);
      expect(filter.left, greaterThanOrEqualTo(heading.right));
      expect(filter.height, greaterThanOrEqualTo(48));
      expect(filter.width, greaterThanOrEqualTo(48));
      expect(tester.getCenter(arrow).dy, closeTo(filter.center.dy, 1));
      expect(tester.widget<FaIcon>(arrow).size, 12);
      expect(
        tester.widget<TextButton>(trigger).style!.foregroundColor!.resolve({}),
        palette.cyan,
      );
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byKey(const Key('songbook-letter-Z')));
      await tester.pumpAndSettle();
      expect(find.text('Z'), findsOneWidget);
      expect(find.text('Zombie'), findsOneWidget);
      expect(tester.takeException(), isNull);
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
