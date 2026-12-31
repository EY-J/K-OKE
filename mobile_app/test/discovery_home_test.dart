import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/songbook/song_discovery.dart';
import 'package:koke_mobile/songbook/trending_songs.dart';
import 'package:koke_mobile/songbook/dynamic_discovery.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_song_row.dart';
import 'package:koke_mobile/songbook/songbook_modal.dart';
import 'package:koke_mobile/remote_screens.dart';
import 'package:koke_mobile/my_library.dart';
import 'package:koke_mobile/my_library_view.dart';

class _MemoryLibrary implements MyLibraryAccess {
  final saved = <String, LibraryFavorite>{};
  Completer<List<LibraryFavorite>>? pendingFavorites;
  @override
  Future<List<LibraryFavorite>> favorites() async =>
      pendingFavorites == null ? saved.values.toList() : pendingFavorites!.future;
  @override
  Future<void> saveFavorite(LibraryFavorite song) async { saved[song.key] = song; }
  @override
  Future<void> removeFavorite(String key) async { saved.remove(key); }
  @override
  Future<void> saveTvHistory(String tvId, String sessionId, List<SharedPlayedSong> songs) async {}
  @override
  Future<List<SharedPlayedSong>> cachedTvHistory(String tvId, String sessionId) async => const [];
  final hidden = <String>{};
  @override
  Future<Set<String>> hiddenTvHistory(String tvId, String sessionId) async => hidden;
  @override
  Future<void> hideTvHistory(String tvId, String sessionId, String playbackId) async {
    hidden.add(playbackId);
  }
}

class _Discovery implements DiscoveryReader {
  final selected = <String>[];
  final queued = <String>[];
  List<SongbookEntry> opmSongs = const [song];
  int launchCalls = 0;
  Completer<Map<String, List<SongbookEntry>>>? pendingLaunch;
  @override
  Future<Map<String, List<SongbookEntry>>> recommendationsForLaunch() async {
    launchCalls++;
    if (pendingLaunch != null) return pendingLaunch!.future;
    return {
      for (final category in discoveryCategories)
        category.name: category.name == 'OPM Favorites' ? opmSongs : [],
    };
  }

  @override
  Future<List<SongbookEntry>> featured(DiscoveryCategory category) async =>
      category.name == 'OPM Favorites' ? opmSongs : [];
  @override
  Future<void> recordSelection(String id) async => selected.add(id);
  @override
  Future<void> recordQueueAddition(String id) async => queued.add(id);
  @override
  Future<void> close() async {}
}

class _Trending implements TrendingSongsAccess {
  _Trending({this.updatedAt});

  final DateTime? updatedAt;
  Completer<TrendingSnapshot>? pending;
  int loads = 0;
  @override
  Future<TrendingSnapshot> load() async {
    loads++;
    if (pending != null) return pending!.future;
    return TrendingSnapshot([
      for (var i = 0; i < 6; i++)
        TrendingSong(
          i.toString().padLeft(11, '0'),
          'Trending title $i',
          'Artist $i',
        ),
    ], updatedAt ?? DateTime.utc(2026, 11, 28));
  }

  @override
  Future<void> close() async {}
}

const song = SongbookEntry(
  id: 'real-source-id',
  originalNumber: '8009',
  title: 'Totoy Bibo',
  artist: 'Vhong Navarro',
  category: 'OPM',
  sourcePage: 6,
);

class _Search implements LiveKaraokeAccess {
  final queries = <String>[];
  List<LiveKaraokeResult> response = [];
  @override
  Future<List<LiveKaraokeResult>> search(String query) async {
    queries.add(query);
    return response;
  }

  @override
  Future<LiveKaraokeResult?> revalidate(LiveKaraokeResult result) async =>
      result;
}

class _WritableSession extends SharedSessionConnection {
  final added = <String>[];
  @override
  bool get canWrite => true;
  @override
  String? get nickname => 'Alex';
  @override
  Future<SharedCommandResult> addVideo(
    String videoId,
    String title,
    String channel,
  ) async {
    added.add(videoId);
    return const SharedCommandResult(true, 'accepted');
  }
}

class _IdleQueueSession extends _WritableSession {
  _IdleQueueSession() {
    state = 'joined';
  }

  @override
  bool get hasAuthoritativeSnapshot => state == 'joined';
}

class _EmptyHistorySession extends SharedSessionConnection {
  @override
  bool get historySynchronized => true;
}

class _QueueSongbook implements SongbookReader {
  @override
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter = '',
    String query = '',
    int page = 0,
  }) async => [song];

  @override
  Future<void> close() async {}
}

class _Online implements DynamicDiscoveryAccess {
  bool cachedPool = false;
  final fetchedAt = DateTime.utc(2026, 12, 12);
  @override
  Future<List<TrendingSong>> cached(DiscoveryCategory category) async =>
      cachedPool ? _songs : const [];
  @override
  Future<DateTime?> cachedUpdatedAt(DiscoveryCategory category) async => fetchedAt;
  static final _songs = [
    for (var i = 0; i < 10; i++)
      TrendingSong(
        i.toString().padLeft(11, '0'),
        'Online song $i',
        'Online artist $i',
      ),
  ];
  int loads = 0;
  final Map<String, int> loadsByCategory = {};
  @override
  Future<CategoryRecommendations> load(DiscoveryCategory category) async {
    loads++;
    loadsByCategory.update(
      category.name,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    return CategoryRecommendations([
      for (var i = 0; i < 10; i++)
        TrendingSong(
          i.toString().padLeft(11, '0'),
          'Online song $i',
          'Online artist $i',
        ),
    ]);
  }

  @override
  Future<void> close() async {}
}

class _OfflineDynamic implements DynamicDiscoveryAccess {
  @override
  Future<List<TrendingSong>> cached(DiscoveryCategory category) async =>
      const [];
  @override
  Future<DateTime?> cachedUpdatedAt(DiscoveryCategory category) async => null;
  @override
  Future<CategoryRecommendations> load(DiscoveryCategory category) async =>
      const CategoryRecommendations([]);
  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('Discover shows five placeholders until its first page loads', (tester) async {
    final discovery = _Discovery()
      ..pendingLaunch = Completer<Map<String, List<SongbookEntry>>>();
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      initialDiscoveryPage: 1, sharedSession: session,
      discoveryAccess: discovery, trendingSongsAccess: _Trending(),
      dynamicDiscoveryAccess: _OfflineDynamic(), searchAccess: _Search(),
      openLibraryStore: () async => _MemoryLibrary(),
    )));
    await tester.pump();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNWidgets(5));
    discovery.pendingLaunch!.complete({
      for (final category in discoveryCategories)
        category.name: category.name == 'OPM Favorites' ? [song] : [],
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNothing);
    expect(find.text('Totoy Bibo'), findsOneWidget);
  });

  testWidgets('Discover reports a load failure and retries without losing navigation', (
    tester,
  ) async {
    final discovery = _Discovery()
      ..pendingLaunch = Completer<Map<String, List<SongbookEntry>>>();
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.light,
      home: HomeScreen(
        initialDiscoveryPage: 1,
        sharedSession: session,
        discoveryAccess: discovery,
        trendingSongsAccess: _Trending(),
        dynamicDiscoveryAccess: _OfflineDynamic(),
        searchAccess: _Search(),
        openLibraryStore: () async => _MemoryLibrary(),
      ),
    ));
    await tester.pump();
    discovery.pendingLaunch!.completeError(StateError('Local fixture failure'));
    await tester.pumpAndSettle();
    expect(find.text('Discovery unavailable'), findsOneWidget);
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNothing);
    discovery.pendingLaunch = null;
    final retry = find.text('Retry');
    await Scrollable.ensureVisible(tester.element(retry), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Totoy Bibo'), findsOneWidget);
    expect(find.text('Discovery unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trending skeleton only appears during the pending first load', (
    tester,
  ) async {
    final trending = _Trending()..pending = Completer<TrendingSnapshot>();
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      initialDiscoveryPage: 0,
      sharedSession: session,
      discoveryAccess: _Discovery(),
      trendingSongsAccess: trending,
      dynamicDiscoveryAccess: _OfflineDynamic(),
      searchAccess: _Search(),
      openLibraryStore: () async => _MemoryLibrary(),
    )));
    await tester.pump();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNWidgets(5));
    expect(find.text('No identifiable chart songs available yet.'), findsNothing);

    trending.pending!.complete(TrendingSnapshot(
      const [TrendingSong('abc12345678', 'Cached trending song', 'Artist')],
      DateTime.now(),
    ));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_song_row')), findsNothing);
    expect(find.text('Cached trending song'), findsOneWidget);
  });
  testWidgets('Home hierarchy fits target phone width and height pairs', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    for (final (width, height) in [
      (320.0, 568.0),
      (320.0, 640.0),
      (360.0, 720.0),
      (375.0, 800.0),
      (393.0, 852.0),
      (390.0, 640.0),
      (412.0, 900.0),
      (430.0, 720.0),
      (430.0, 932.0),
      (480.0, 800.0),
    ]) {
      tester.view.physicalSize = Size(width, height);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: HomeScreen(
            key: ValueKey((width, height)),
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: _Discovery(),
            searchAccess: _Search(),
            onToggleTheme: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final songbook = tester.getRect(
        find.byKey(const Key('home-action-songbook')),
      );
      final remote = tester.getRect(
        find.byKey(const Key('home-action-remote')),
      );
      expect(songbook.top, remote.top);
      expect(songbook.right, lessThan(remote.left));
      expect(tester.getSize(find.byKey(const Key('theme_toggle'))).width,
        greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byKey(const Key('theme_toggle'))).height,
        greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byKey(const Key('home_search_bar'))).height,
        greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byKey(const Key('home_search_icon'))).width,
        greaterThanOrEqualTo(48));
      await tester.ensureVisible(find.text('Totoy Bibo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SongbookSongRow), findsOneWidget);
      expect(
        find.byKey(const Key('songbook-number-real-source-id')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('songbook-search-real-source-id')),
        findsOneWidget,
      );
      expect(tester.getSize(find.byKey(const Key('songbook-search-real-source-id'))).width,
        greaterThanOrEqualTo(48));
      final discoverRow = find.byType(SongbookSongRow);
      expect(
        find.descendant(of: discoverRow, matching: find.byType(IconButton)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: discoverRow,
          matching: find.byIcon(FontAwesomeIcons.music.data),
        ),
        findsOneWidget,
      );
      expect(tester.widget<Text>(find.text('Totoy Bibo')).style?.fontSize, 16);
      expect(
        tester.widget<Text>(find.text('Vhong Navarro')).style?.fontSize,
        13,
      );
    }
  });

  testWidgets('Home cards retain readable hierarchy at 120% and 150% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    for (final scale in [1.2, 1.5]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: HomeScreen(
              initialDiscoveryPage: 1,
              sharedSession: session,
              discoveryAccess: _Discovery(),
              searchAccess: _Search(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Songbook'), findsOneWidget);
      expect(find.text('Connection'), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('home-action-songbook'))).right,
        lessThan(
          tester.getRect(find.byKey(const Key('home-action-remote'))).left,
        ),
      );
    }
  });

  testWidgets('Home remains scrollable in phone landscape', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Totoy Bibo'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Totoy Bibo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('carousel dots track the category and card fits its content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discovery_category_chips')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('discovery-category-OPM Favorites'));
    final row = find.byType(SongbookSongRow);
    final firstDot = find.byKey(const Key('discovery-dot-1'));
    final nextDot = find.byKey(const Key('discovery-dot-2'));
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(tester.getSemantics(firstDot), isSemantics(
      label: 'OPM Favorites', isButton: true, isSelected: true, hasTapAction: true,
    ));
    expect(tester.getSemantics(nextDot), isSemantics(
      label: 'International Hits', isButton: true, isSelected: false, hasTapAction: true,
    ));
    semantics.dispose();
    expect(find.byType(SongbookSongRow), findsOneWidget);
    expect(
      tester.getRect(card).bottom - tester.getRect(row).bottom,
      lessThan(30),
    );
    final glyph = find.byKey(const Key('discovery-glyph-1'));
    expect(tester.getRect(glyph).top - tester.getRect(card).bottom, 16);
    expect(tester.getSize(glyph), const Size(16, 6));
    final footer = find.text('Privacy & Legal');
    expect(
      tester.getRect(footer).top - tester.getRect(glyph).bottom,
      inInclusiveRange(24, 32),
    );
    await tester.tap(find.byKey(const Key('discovery-dot-2')));
    await tester.pumpAndSettle();
    expect(find.text('International Hits'), findsOneWidget);
    expect(find.text('Recognizable international songs'), findsOneWidget);
    expect(
      find.byKey(const Key('discovery-category-International Hits')),
      findsOneWidget,
    );
    expect(find.byType(SongbookSongRow), findsNothing);
    final second = tester.widget<AnimatedContainer>(
      find.byKey(const Key('discovery-glyph-2')),
    );
    expect(second.constraints?.maxWidth, 16);
    expect(tester.takeException(), isNull);
  });

  testWidgets('five long rows grow the card without clipping at 150% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    final discovery = _Discovery()
      ..opmSongs = List.generate(
        5,
        (index) => SongbookEntry(
          id: 'long-$index',
          originalNumber: '${8009 + index}',
          title: 'A Long Karaoke Title That Wraps $index',
          artist: 'A Performer With a Long Name $index',
          category: 'OPM',
          sourcePage: 6,
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: HomeScreen(
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: discovery,
            dynamicDiscoveryAccess: _OfflineDynamic(),
            openLibraryStore: () async => _MemoryLibrary(),
            searchAccess: _Search(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('discovery_carousel')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(SongbookSongRow), findsNWidgets(5));
    final lastRow = find.byType(SongbookSongRow).last;
    await tester.ensureVisible(lastRow);
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('discovery-category-OPM Favorites'));
    expect(
      tester.getRect(card).bottom - tester.getRect(lastRow).bottom,
      lessThan(30),
    );
    expect(
      tester.getRect(find.byKey(const Key('discovery-glyph-0'))).top,
      greaterThan(tester.getRect(card).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('carousel slides both ways and windows compact dots', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    final discovery = _Discovery();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: discovery,
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Discover Songs'), findsOneWidget);
    expect(find.text('OPM Favorites'), findsOneWidget);
    expect(find.text('Totoy Bibo'), findsOneWidget);
    expect(discovery.launchCalls, 1);

    final carousel = find.byKey(const Key('discovery_carousel'));
    await tester.ensureVisible(carousel);
    await tester.pumpAndSettle();
    final opm = find.byKey(const Key('discovery-category-OPM Favorites'));
    final initialLeft = tester.getRect(opm).left;
    await tester.drag(carousel, const Offset(-220, 0));
    await tester.pump();
    final international = find.byKey(
      const Key('discovery-category-International Hits'),
    );
    final incomingStart = tester.getRect(international).left;
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.getRect(international).left, lessThan(incomingStart));
    expect(tester.getRect(opm).left, lessThan(initialLeft));
    await tester.pumpAndSettle();
    expect(find.text('International Hits'), findsOneWidget);
    expect(find.text('Recognizable international songs'), findsOneWidget);

    await tester.drag(carousel, const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(find.text('OPM Favorites'), findsOneWidget);
    expect(find.text('Totoy Bibo'), findsOneWidget);

    final firstGlyph = find.byKey(const Key('discovery-glyph-0'));
    final activeGlyph = find.byKey(const Key('discovery-glyph-1'));
    final lastGlyph = find.byKey(const Key('discovery-glyph-2'));
    expect(tester.getSize(activeGlyph), const Size(16, 6));
    expect(tester.getSize(lastGlyph), const Size(6, 6));
    expect(
      tester.getRect(activeGlyph).left - tester.getRect(firstGlyph).right,
      8,
    );
    expect(
      tester.getRect(lastGlyph).left - tester.getRect(activeGlyph).right,
      8,
    );
    expect(
      (tester.getRect(firstGlyph).left + tester.getRect(lastGlyph).right) / 2,
      tester.getRect(carousel).center.dx,
    );
    List<int> visibleDots() => [
      for (var index = 0; index < discoveryCategories.length; index++)
        if (find.byKey(Key('discovery-dot-$index')).evaluate().isNotEmpty) index,
    ];
    expect(visibleDots(), [0, 1, 2]);
    for (final index in visibleDots()) {
      expect(tester.getSize(find.byKey(Key('discovery-dot-$index'))),
        const Size(48, 48));
    }
    await tester.tap(lastGlyph);
    await tester.pumpAndSettle();
    expect(find.text('International Hits'), findsOneWidget);
    expect(visibleDots(), [1, 2, 3]);
    for (final index in [3, 4, 5, 6, 7]) {
      final target = find.byKey(Key('discovery-dot-$index'));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(find.text('Christmas Favorites'), findsOneWidget);
    expect(visibleDots(), [5, 6, 7]);
    expect(tester.getSize(find.byKey(const Key('discovery-glyph-7'))),
      const Size(16, 6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('carousel advances every five seconds with a horizontal slide', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('discovery-category-OPM Favorites'));
    final firstLeft = tester.getRect(first).left;
    await tester.pump(const Duration(seconds: 4));
    expect(first, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    final second = find.byKey(
      const Key('discovery-category-International Hits'),
    );
    final enteringLeft = tester.getRect(second).left;
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getRect(second).left, lessThan(enteringLeft));
    expect(tester.getRect(first).left, lessThan(firstLeft));
    await tester.pumpAndSettle();
    expect(second, findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('discovery-glyph-2'))),
      const Size(16, 6),
    );
  });

  testWidgets('empty Queue opens existing search and Songbook then returns in place', (
    tester,
  ) async {
    final session = _IdleQueueSession();
    addTearDown(session.dispose);
    final search = _Search()
      ..response = [
        LiveKaraokeResult(
          videoId: 'aS2mCY0o12k',
          title: 'Queue search result',
          description: 'Fixture',
          channelTitle: 'Channel',
          searchQuery: 'Karaoke',
          checkedAt: DateTime.utc(2026, 1, 1),
        ),
      ];
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.dark,
      home: HomeScreen(
        sharedSession: session,
        discoveryAccess: _Discovery(),
        searchAccess: search,
        openSongbookRepository: () async => _QueueSongbook(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-action-queue')));
    await tester.pumpAndSettle();
    final queue = find.byType(PhoneQueueScreen);
    final queueElement = tester.element(queue);
    await tester.tap(find.text('Search songs'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('floating_search_field'));
    expect(field, findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(field, 'Karaoke');
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    expect(find.text('Queue search result'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(tester.element(queue), same(queueElement));

    await tester.tap(find.text('Open Songbook'));
    await tester.pumpAndSettle();
    final songbook = find.byType(SongbookModal);
    expect(songbook, findsOneWidget);
    await tester.tap(find.byTooltip('Close songbook'));
    await tester.pumpAndSettle();
    expect(tester.element(queue), same(queueElement));

    await tester.tap(find.text('Open Songbook'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: songbook,
      matching: find.byKey(const Key('songbook-search-real-source-id')),
    ));
    await tester.pumpAndSettle();
    expect(field, findsOneWidget);
    expect(search.queries, ['Karaoke', 'Totoy Bibo Vhong Navarro']);
    expect(session.added, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.element(queue), same(queueElement));
    expect(queue, findsOneWidget);
  });

  testWidgets('carousel rests behind Queue and resumes after closing it', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-action-queue')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 12));
    await tester.tap(find.descendant(
      of: find.byType(PhoneQueueScreen),
      matching: find.byTooltip('Back'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('OPM Favorites'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('International Hits'), findsOneWidget);
  });

  testWidgets('carousel rests under floating search and resumes on dismissal', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 12));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('OPM Favorites'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('International Hits'), findsOneWidget);
  });

  testWidgets('automatic rotation wraps last category to first', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          sharedSession: session,
          discoveryAccess: _Discovery(),
          trendingSongsAccess: _Trending(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    await tester.pumpAndSettle();
    for (var index = 1; index < discoveryCategories.length; index++) {
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.byKey(
          Key('discovery-category-${discoveryCategories[index].name}'),
        ),
        findsOneWidget,
        reason: 'category index $index',
      );
      if (index < discoveryCategories.length - 1) {
        await tester.pumpAndSettle();
      }
    }
    expect(
      find.byKey(const Key('discovery-category-Christmas Favorites')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    expect(
      find.byKey(const Key('discovery-category-Trending Now')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('discovery-dot-0')), findsOneWidget);
  });

  testWidgets(
    'Trending Now reuses song rows and opens existing karaoke search',
    (tester) async {
      final session = SharedSessionConnection();
      final search = _Search();
      final trending = _Trending();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            sharedSession: session,
            discoveryAccess: _Discovery(),
            trendingSongsAccess: trending,
            searchAccess: search,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
      expect(find.text('Trending Now'), findsOneWidget);
      expect(find.text('Popular songs this season'), findsOneWidget);
      expect(find.byType(SongbookSongRow), findsNWidgets(5));
      expect(find.text('NEW'), findsNothing);
      expect(find.textContaining('Released'), findsNothing);
      expect(find.textContaining('Source: YouTube'), findsNothing);
      expect(trending.loads, 1);
      final firstIds = tester
          .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
          .map((row) => row.entry.id)
          .toSet();
      final trendingRowHeight = tester
          .getSize(find.byType(SongbookSongRow).first)
          .height;
      await tester.ensureVisible(find.byKey(const Key('discovery-dot-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('discovery-dot-1')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('OPM Favorites'), findsOneWidget);
      expect(
        tester.getSize(find.byType(SongbookSongRow).first).height,
        trendingRowHeight,
      );
      await tester.ensureVisible(find.byKey(const Key('discovery-dot-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('discovery-dot-0')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(trending.loads, 2);
      final secondIds = tester
          .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
          .map((row) => row.entry.id)
          .toSet();
      expect(secondIds, isNot(firstIds));
      final selected = tester
          .widget<SongbookSongRow>(find.byType(SongbookSongRow).first)
          .entry;
      await tester.tap(
        find.byTooltip('Search karaoke for ${selected.title}').first,
      );
      await tester.pumpAndSettle();
      expect(search.queries.single, '${selected.title} ${selected.artist}');
    },
  );

  testWidgets(
    'manual swipe resets rotation and active swipe is not interrupted',
    (tester) async {
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: _Discovery(),
            searchAccess: _Search(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final carousel = find.byKey(const Key('discovery_carousel'));
      await tester.ensureVisible(carousel);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      final gesture = await tester.startGesture(tester.getCenter(carousel));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-190, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('OPM Favorites'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('International Hits'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('International Hits'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Love Songs'), findsOneWidget);
    },
  );

  testWidgets('pagination tap resets the automatic rotation interval', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.byKey(const Key('discovery-dot-2')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('International Hits'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Love Songs'), findsOneWidget);
  });

  testWidgets(
    'rotation pauses in background, resumes, and cancels on dispose',
    (tester) async {
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: _Discovery(),
            searchAccess: _Search(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('OPM Favorites'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('International Hits'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 12));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion disables automatic category changes', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: HomeScreen(
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: _Discovery(),
            searchAccess: _Search(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('OPM Favorites'), findsOneWidget);
  });

  testWidgets(
    'suggestion uses existing search and never queues automatically',
    (tester) async {
      final session = SharedSessionConnection();
      final discovery = _Discovery();
      final search = _Search();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            initialDiscoveryPage: 1,
            sharedSession: session,
            discoveryAccess: discovery,
            searchAccess: search,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Totoy Bibo'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('floating_search_field')), findsOneWidget);
      expect(search.queries, ['Totoy Bibo Vhong Navarro']);
      expect(discovery.selected, ['real-source-id']);
      expect(discovery.queued, isEmpty);
    },
  );

  testWidgets('fifth shared row launches the existing karaoke search', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    final discovery = _Discovery()
      ..opmSongs = [
        song,
        for (var index = 1; index < 4; index++)
          SongbookEntry(
            id: 'song-$index',
            originalNumber: '${8009 + index}',
            title: 'Song $index',
            artist: 'Artist $index',
            category: 'OPM',
            sourcePage: 6,
          ),
        const SongbookEntry(
          id: 'fifth',
          originalNumber: '8013',
          title: 'Fifth Song',
          artist: 'Fifth Artist',
          category: 'OPM',
          sourcePage: 6,
        ),
      ];
    final search = _Search();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: discovery,
          searchAccess: search,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SongbookSongRow), findsNWidgets(5));
    final fifth = find.byKey(const Key('songbook-search-fifth'));
    await tester.ensureVisible(fifth);
    await tester.pumpAndSettle();
    await tester.tap(fifth);
    await tester.pumpAndSettle();
    expect(search.queries, ['Fifth Song Fifth Artist']);
    expect(discovery.selected, ['fifth']);
    expect(find.byKey(const Key('floating_search_field')), findsOneWidget);
  });

  testWidgets('local queue count records only accepted suggestion-origin add', (
    tester,
  ) async {
    final session = _WritableSession();
    final discovery = _Discovery();
    final search = _Search()
      ..response = [
        LiveKaraokeResult(
          videoId: 'aS2mCY0o12k',
          title: 'Totoy Bibo Karaoke',
          description: 'Karaoke',
          channelTitle: 'KaraokeyTV',
          searchQuery: 'Totoy Bibo',
          checkedAt: DateTime.utc(2026, 1, 1),
        ),
      ];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: discovery,
          searchAccess: search,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Totoy Bibo'));
    await tester.pumpAndSettle();
    expect(session.added, isEmpty);
    expect(discovery.queued, isEmpty);
    await tester.tap(find.byTooltip('Add to queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pumpAndSettle();
    expect(session.added, ['aS2mCY0o12k']);
    expect(discovery.queued, ['real-source-id']);
  });
  testWidgets('fresh Trending Now skips repeated cache loads on revisit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    final trending = _Trending(updatedAt: DateTime.now());
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          sharedSession: session,
          discoveryAccess: _Discovery(),
          trendingSongsAccess: trending,
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    expect(trending.loads, 1);
    await tester.tap(find.byKey(const Key('discovery-dot-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('discovery-dot-0')));
    await tester.pumpAndSettle();
    expect(trending.loads, 1);
  });

  testWidgets('populated online category skips repeated cache loads', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    final online = _Online();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          dynamicDiscoveryAccess: online,
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tapDot(int index) async {
      final dot = find.byKey(Key('discovery-dot-$index'));
      await tester.ensureVisible(dot);
      await tester.pumpAndSettle();
      expect(dot.hitTestable(), findsOneWidget);
      await tester.tap(dot);
      await tester.pumpAndSettle();
    }

    await tapDot(2);
    await tapDot(1);
    expect(online.loadsByCategory['OPM Favorites'], 1);
    await tapDot(2);
    await tapDot(1);
    expect(online.loadsByCategory['OPM Favorites'], 1);
  });

  testWidgets('online category shows music notes, rotates, and searches', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final online = _Online();
    final search = _Search();
    final library = _MemoryLibrary();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          dynamicDiscoveryAccess: online,
          searchAccess: search,
          openLibraryStore: () async => library,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    Future<void> tapDot(int index) async {
      final dot = find.byKey(Key('discovery-dot-$index'));
      await tester.ensureVisible(dot);
      await tester.pumpAndSettle();
      await tester.tap(dot);
      await tester.pumpAndSettle();
    }
    await tapDot(2);
    await tapDot(1);
    await tapDot(2);
    await tapDot(1);
    expect(find.text('ONLINE'), findsNothing);
    final rows = find.byType(SongbookSongRow);
    final note = find.descendant(
      of: rows.first,
      matching: find.byIcon(FontAwesomeIcons.music.data),
    );
    final firstTitle = tester.widget<SongbookSongRow>(rows.first).entry.title;
    expect(tester.widget<FaIcon>(note).size, 20);
    expect(
      tester.widget<FaIcon>(note).color,
      KokeColors.of(tester.element(note)).cyan,
    );
    expect(
      tester.getTopLeft(find.text(firstTitle)).dx - tester.getRect(note).right,
      12,
    );
    expect(
      find.descendant(of: rows, matching: find.byType(IconButton)),
      findsNWidgets(5),
    );
    final first = tester
        .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
        .map((row) => row.entry.id)
        .toSet();
    expect(first, hasLength(5));
    await tapDot(2);
    await tapDot(1);
    final second = tester
        .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
        .map((row) => row.entry.id)
        .toSet();
    expect(first.intersection(second), isEmpty);
    if (!tester.widget<SongbookSongRow>(find.byType(SongbookSongRow).first)
        .entry.title.startsWith('Online song')) {
      await tapDot(2);
      await tapDot(1);
    }
    final selected = tester
        .widget<SongbookSongRow>(find.byType(SongbookSongRow).first)
        .entry;
    expect(selected.title, startsWith('Online song'));
    expect(find.byTooltip('Save to Favorites'), findsNothing);
    expect(await library.favorites(), isEmpty);
    final searchAction = find.byTooltip('Search karaoke for ${selected.title}').first;
    await tester.ensureVisible(searchAction);
    await tester.tap(searchAction);
    await tester.pumpAndSettle();
    expect(search.queries, ['${selected.title} ${selected.artist}']);
    expect(online.loads, greaterThan(0));
  });
  testWidgets('offline fallback rotates when its category reappears', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    final discovery = _Discovery()
      ..opmSongs = [
        for (var i = 0; i < 8; i++)
          SongbookEntry(
            id: 'offline-$i',
            originalNumber: '${8000 + i}',
            title: 'Offline song $i',
            artist: 'Artist $i',
            category: 'OPM',
            sourcePage: 1,
          ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: discovery,
          dynamicDiscoveryAccess: _OfflineDynamic(),
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    expect(find.byTooltip('Close songbook'), findsNothing);
    final first = tester
        .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
        .map((row) => row.entry.id)
        .toSet();
    expect(first, hasLength(5));
    await tester.tap(find.byKey(const Key('discovery-dot-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('discovery-dot-1')));
    await tester.pumpAndSettle();
    final second = tester
        .widgetList<SongbookSongRow>(find.byType(SongbookSongRow))
        .map((row) => row.entry.id)
        .toSet();
    expect(second, hasLength(5));
    expect(second, isNot(first));
  });

  testWidgets('cached online and Songbook alternate on category reentry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    final online = _Online()..cachedPool = true;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialDiscoveryPage: 1,
          sharedSession: session,
          discoveryAccess: _Discovery(),
          dynamicDiscoveryAccess: online,
          searchAccess: _Search(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('discovery_carousel')));
    expect(find.text('ONLINE'), findsNothing);
    Future<void> tapDot(int index) async {
      final dot = find.byKey(Key('discovery-dot-$index'));
      await tester.ensureVisible(dot);
      await tester.pumpAndSettle();
      await tester.tap(dot);
      await tester.pumpAndSettle();
    }
    await tapDot(2);
    await tapDot(1);
    expect(find.byTooltip('Close songbook'), findsNothing);
    expect(find.text('Totoy Bibo'), findsOneWidget);
    await tapDot(2);
    await tapDot(1);
    expect(find.text('ONLINE'), findsNothing);
  });

  testWidgets('My Library centers both empty-state icons at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = _EmptyHistorySession();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.dark,
      home: HomeScreen(
        sharedSession: session,
        discoveryAccess: _Discovery(),
        searchAccess: _Search(),
        openLibraryStore: () async => _MemoryLibrary(),
      ),
    ));
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('my_library_entry'));
    await tester.scrollUntilVisible(
      entry,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
    await tester.pumpAndSettle();
    expect(entry.hitTestable(), findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.byType(FaIcon)),
      findsNothing,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Recently Played'), findsOneWidget);

    void checkEmptyState(FaIconData glyph, String title, String description) {
      final library = find.byType(MyLibraryView);
      final icon = find.descendant(of: library, matching: find.byIcon(glyph.data));
      final heading = find.text(title);
      final body = find.text(description);
      final box = tester.getRect(icon);
      final headingBox = tester.getRect(heading);
      final bodyBox = tester.getRect(body);
      final tabs = tester.getRect(find.descendant(of: library, matching: find.byType(TabBar)));
      expect(box.width, 24);
      expect(box.left - tester.getRect(library).left, 24);
      expect(tester.widget<Icon>(icon).color, KokeColors.dark.cyan);
      expect(headingBox.left - box.right, 16);
      expect(headingBox.top - tabs.bottom, closeTo(28, .1));
      expect(bodyBox.top - headingBox.bottom, 4);
      expect(box.center.dy, closeTo((headingBox.top + bodyBox.bottom) / 2, .1));
      final titleStyle = tester.widget<Text>(heading).style!;
      final bodyStyle = tester.widget<Text>(body).style!;
      expect((titleStyle.fontSize, titleStyle.fontWeight), (16, FontWeight.w600));
      expect((bodyStyle.fontSize, bodyStyle.fontWeight), (14, FontWeight.w400));
    }

    checkEmptyState(
      FontAwesomeIcons.solidHeart,
      'No favorites yet',
      'Tap the heart beside a song to save it here.',
    );
    await tester.tap(find.text('Recently Played'));
    await tester.pumpAndSettle();
    checkEmptyState(
      FontAwesomeIcons.clockRotateLeft,
      'No songs played on this TV yet',
      'Finished songs will appear here.',
    );
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(entry, findsOneWidget);
  });

  testWidgets('Recently Played swipe deletes only one row and stays hidden after reopen',
      (tester) async {
    final store = _MemoryLibrary();
    store.saved['video:ki6GPleDNPg'] = const LibraryFavorite(
      key: 'video:ki6GPleDNPg', videoId: 'ki6GPleDNPg',
      title: 'Favorite song', addedAtMs: 1);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    session.credential = SharedCredential(
      'tv-a', 'session-a', 'phone-a', 'secret',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().add(const Duration(days: 1)), 'test-pin');
    session.showCachedHistory('tv-a', 'session-a', [
      const SharedPlayedSong(playbackId: 'p1', videoId: 'oneoneone11',
        title: 'First recent song', artist: 'Artist One', channel: 'Karaoke',
        playedAtMs: 1, durationMs: 1000),
      const SharedPlayedSong(playbackId: 'p2', videoId: 'twotwotwo22',
        title: 'Second recent song', artist: 'Artist Two', channel: 'Karaoke',
        playedAtMs: 2, durationMs: 1000),
    ]);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      sharedSession: session, discoveryAccess: _Discovery(),
      searchAccess: _Search(), openLibraryStore: () async => store,
    )));
    await tester.pumpAndSettle();
    Future<void> openRecent() async {
      final entry = find.byKey(const Key('my_library_entry'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recently Played'));
      await tester.pumpAndSettle();
    }
    await openRecent();
    expect(find.text('First recent song'), findsOneWidget);
    expect(find.text('Second recent song'), findsOneWidget);
    await tester.tap(find.byTooltip('Search my library'));
    await tester.pumpAndSettle();
    final filter = find.byKey(const Key('library_search_field'));
    await tester.enterText(filter, 'sEcOND');
    await tester.pumpAndSettle();
    expect(find.text('First recent song'), findsNothing);
    expect(find.text('Second recent song'), findsOneWidget);
    final result = find.text('Second recent song');
    await tester.drag(result, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, findsOneWidget);
    await tester.tap(find.byKey(const Key('delete_history_p2')));
    await tester.pumpAndSettle();
    expect(store.hidden, {'p2'});
    expect(find.text('No matching songs'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear library search'));
    await tester.pumpAndSettle();
    expect(find.text('First recent song'), findsOneWidget);
    expect(result, findsNothing);
    expect(store.saved.containsKey('video:ki6GPleDNPg'), isTrue);
    await tester.tap(find.byTooltip('Save to Favorites'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.saved.containsKey('video:oneoneone11'), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(filter, findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await openRecent();
    expect(find.text('First recent song'), findsOneWidget);
    expect(result, findsNothing);
  });

  testWidgets('My Library shows placeholders only until favorites load', (tester) async {
    final store = _MemoryLibrary()
      ..pendingFavorites = Completer<List<LibraryFavorite>>();
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      sharedSession: session, discoveryAccess: _Discovery(), searchAccess: _Search(),
      openLibraryStore: () async => store,
    )));
    await tester.pump();
    final entry = find.byKey(const Key('my_library_entry'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    expect(find.byKey(const Key('koke_skeleton_library_row')), findsNWidgets(4));
    store.pendingFavorites!.complete([]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_library_row')), findsNothing);
    expect(find.text('No favorites yet'), findsOneWidget);
  });

  for (final (width, height, scale) in [
    (320.0, 568.0, 1.0),
    (320.0, 640.0, 2.0),
    (393.0, 852.0, 1.3),
    (430.0, 932.0, 1.5),
    (800.0, 360.0, 1.5),
  ]) {
  testWidgets('My Library actions fit ${width}x$height at ${scale}x text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _MemoryLibrary();
    store.saved['songbook:long'] = const LibraryFavorite(
      key: 'songbook:long',
      title: 'A Very Long Song Title That Needs Room Beside Library Actions',
      artist: 'A Very Long Artist Name',
      thumbnailUrl: 'https://example.invalid/koke-fixture.png',
      addedAtMs: 1,
    );
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
      await tester.pumpWidget(MaterialApp(theme: KokeThemes.light, home: MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: HomeScreen(
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
          openLibraryStore: () async => store,
        ),
      )));
      await tester.pumpAndSettle();
      final entry = find.byKey(const Key('my_library_entry'));
      await tester.scrollUntilVisible(entry, 180,
        scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
      await tester.pumpAndSettle();
      expect(entry.hitTestable(), findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('A Very Long Song Title That Needs Room Beside Library Actions'),
        findsOneWidget);
      final thumbnail = find.descendant(of: find.byType(ListTile), matching: find.byType(Image));
      expect(tester.widget<Image>(thumbnail).fit, BoxFit.contain);
      expect(tester.getSize(thumbnail), const Size(64, 36));
      expect(find.byTooltip('Add to queue'), findsNothing);
      final heart = tester.getRect(find.byTooltip('Remove from Favorites'));
      final row = tester.getRect(find.byType(ListTile).last);
      expect(heart.width, greaterThanOrEqualTo(48));
      expect(heart.height, greaterThanOrEqualTo(48));
      expect(row.right - heart.right, 24);
      expect(tester.getRect(thumbnail).left - row.left, 24);
  });
  }

  testWidgets('My Library filters local titles, artists and channels across tabs', (
    tester,
  ) async {
    const first = LibraryFavorite(
      key: 'favorite:one',
      title: 'Morning Song',
      artist: 'Alice Example',
      channel: 'Studio Favorites',
      addedAtMs: 1,
    );
    const second = LibraryFavorite(
      key: 'favorite:two',
      title: 'Studio Duet',
      artist: 'Bob Example',
      addedAtMs: 2,
    );
    const recent = SharedPlayedSong(
      playbackId: 'history-studio',
      videoId: 'twotwotwo22',
      title: 'Evening Song',
      artist: 'Recent Artist',
      channel: 'Studio History',
      playedAtMs: 5,
      durationMs: 1000,
    );
    final store = _MemoryLibrary()
      ..saved[first.key] = first
      ..saved[second.key] = second;
    final search = _Search();
    final session = SharedSessionConnection()
      ..credential = SharedCredential(
        'tv-a', 'session-a', 'phone-a', 'test-fixture',
        Uri.parse('wss://192.0.2.1:8766'),
        DateTime.now().add(const Duration(days: 1)), 'test-pin',
      );
    addTearDown(session.dispose);
    session.showCachedHistory('tv-a', 'session-a', [recent]);
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.dark,
      home: HomeScreen(
        sharedSession: session,
        discoveryAccess: _Discovery(),
        searchAccess: search,
        openLibraryStore: () async => store,
      ),
    ));
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('my_library_entry'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byTooltip('Search my library'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    final field = find.byKey(const Key('library_search_field'));
    await tester.enterText(field, ' aliCE ');
    await tester.pumpAndSettle();
    expect(find.text(first.title), findsOneWidget);
    expect(find.text(second.title), findsNothing);
    await tester.enterText(field, 'sTuDiO');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text(first.title)).dy,
      lessThan(tester.getTopLeft(find.text(second.title)).dy),
    );
    await tester.tap(find.text('Recently Played'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'sTuDiO');
    expect(find.text(recent.title), findsOneWidget);
    await tester.enterText(field, 'irrelevant');
    await tester.pumpAndSettle();
    expect(find.text('No matching songs'), findsOneWidget);
    expect(find.text(recent.title), findsNothing);
    await tester.tap(find.byTooltip('Clear library search'));
    await tester.pumpAndSettle();
    expect(find.text(recent.title), findsOneWidget);
    expect(find.byTooltip('Clear library search'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text(recent.title), findsOneWidget);
    expect(search.queries, isEmpty);
    expect(await store.favorites(), [first, second]);
  });

  testWidgets('Library timestamps use local calendar days across year boundaries', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (inner) {
        context = inner;
        return const SizedBox.shrink();
      }),
    ));
    final newYear = DateTime(2026, 1, 1, 23);
    String display(DateTime played, [DateTime? now]) => formatLibraryPlayedAt(
      context, played.millisecondsSinceEpoch, now: now ?? newYear,
    );
    expect(display(DateTime(2026, 1, 1, 20, 44)), 'Today, 8:44 PM');
    expect(display(DateTime(2025, 12, 31, 19, 30)), 'Yesterday, 7:30 PM');
    expect(display(DateTime(2025, 12, 26, 18, 15)), 'Friday, 6:15 PM');
    expect(display(DateTime(2025, 12, 25, 20, 30)), 'Dec 25, 2025, 8:30 PM');
    expect(
      display(DateTime(2026, 12, 15, 20, 30), DateTime(2026, 12, 29)),
      'Dec 15, 8:30 PM',
    );
    expect(
      display(DateTime(2025, 12, 31, 23, 59), DateTime(2026, 1, 1, 0, 1)),
      'Yesterday, 11:59 PM',
    );
  });

  testWidgets('My Library row taps confirm once and hearts stay independent', (
    tester,
  ) async {
    const saved = LibraryFavorite(
      key: 'video:ki6GPleDNPg',
      videoId: 'ki6GPleDNPg',
      title: 'Favorite video',
      artist: 'Favorite artist',
      channel: 'Karaoke channel',
      queueTitle: 'Favorite video karaoke',
      thumbnailUrl: 'https://example.invalid/fixture.png',
      addedAtMs: 1,
    );
    const recent = SharedPlayedSong(
      playbackId: 'recent',
      videoId: 'twotwotwo22',
      title: 'Recent video',
      artist: 'Recent artist',
      channel: 'Karaoke channel',
      playedAtMs: 5,
      durationMs: 1000,
    );
    final store = _MemoryLibrary()..saved[saved.key] = saved;
    final session = _WritableSession()
      ..credential = SharedCredential(
        'tv-a', 'session-a', 'phone-a', 'test-fixture',
        Uri.parse('wss://192.0.2.1:8766'),
        DateTime.now().add(const Duration(days: 1)), 'test-pin',
      );
    addTearDown(session.dispose);
    session.showCachedHistory('tv-a', 'session-a', [recent]);
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.dark,
        home: HomeScreen(
          sharedSession: session,
          discoveryAccess: _Discovery(),
          searchAccess: _Search(),
          openLibraryStore: () async => store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> openLibrary() async {
      final entry = find.byKey(const Key('my_library_entry'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
    }

    await openLibrary();
    final favoriteTitle = find.text(saved.title);
    final favoriteRow = find.ancestor(
      of: favoriteTitle,
      matching: find.byType(ListTile),
    );
    final thumbnail = find.descendant(
      of: favoriteRow,
      matching: find.byType(Image),
    );
    final semantics = tester.ensureSemantics();
    final titleNode = tester.getSemantics(favoriteTitle);
    expect(titleNode.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(titleNode.hintOverrides?.onTapHint, 'Add to Queue');
    semantics.dispose();
    await tester.tap(thumbnail);
    await tester.tap(favoriteTitle, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AlertDialog, 'Add to Queue'), findsOneWidget);
    expect(session.added, isEmpty);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(session.added, isEmpty);

    await openLibrary();
    await tester.tap(find.byTooltip('Remove from Favorites'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(await store.favorites(), isEmpty);

    await tester.tap(find.text('Recently Played'));
    await tester.pumpAndSettle();
    final timestamp = formatLibraryPlayedAt(
      tester.element(find.text(recent.title)),
      recent.playedAtMs,
      now: DateTime.now(),
    );
    await tester.tap(find.text(timestamp));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AlertDialog, 'Add to Queue'), findsOneWidget);
    expect(session.added, isEmpty);
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pumpAndSettle();
    expect(session.added, [recent.videoId]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Library still opens existing Favorites from Discover', (
    tester,
  ) async {
    const saved = LibraryFavorite(
      key: 'songbook:real-source-id',
      sourceId: 'real-source-id',
      title: 'Totoy Bibo',
      addedAtMs: 1,
    );
    final store = _MemoryLibrary()..saved[saved.key] = saved;
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      initialDiscoveryPage: 1,
      sharedSession: session,
      discoveryAccess: _Discovery(),
      searchAccess: _Search(),
      openLibraryStore: () async => store,
    )));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from Favorites'), findsNothing);
    final library = find.byKey(const Key('my_library_entry'));
    await tester.ensureVisible(library);
    await tester.tap(library);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.byTooltip('Remove from Favorites'), findsOneWidget);
    expect(await store.favorites(), [saved]);
  });
}
