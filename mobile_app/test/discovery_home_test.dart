import 'dart:async';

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
import 'package:koke_mobile/my_library.dart';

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
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('songbook-search-real-source-id')),
        findsOneWidget,
      );
      expect(tester.getSize(find.byKey(const Key('songbook-search-real-source-id'))).width,
        greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byKey(const Key('discover-favorite-real-source-id'))).width,
        greaterThanOrEqualTo(48));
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
    expect(find.byType(SongbookSongRow), findsOneWidget);
    expect(
      tester.getRect(card).bottom - tester.getRect(row).bottom,
      lessThan(30),
    );
    expect(
      tester.getRect(firstDot).top - tester.getRect(card).bottom,
      lessThan(12),
    );
    final active = tester.widget<AnimatedContainer>(
      find.descendant(of: firstDot, matching: find.byType(AnimatedContainer)),
    );
    expect(active.constraints?.maxWidth, 18);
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
      find.descendant(
        of: find.byKey(const Key('discovery-dot-2')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(second.constraints?.maxWidth, 18);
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
            searchAccess: _Search(),
          ),
        ),
      ),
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
      tester.getRect(find.byKey(const Key('discovery-dot-0'))).top,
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
    expect(find.text('DISCOVER SONGS'), findsOneWidget);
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

    final dot0 = find.descendant(
      of: find.byKey(const Key('discovery-dot-1')),
      matching: find.byType(AnimatedContainer),
    );
    final dot1 = find.descendant(
      of: find.byKey(const Key('discovery-dot-2')),
      matching: find.byType(AnimatedContainer),
    );
    expect(tester.getSize(dot0).width, 18);
    expect(tester.getSize(dot1).width, 7);
    expect(
      tester.getRect(dot1).left - tester.getRect(dot0).right,
      inInclusiveRange(5, 7),
    );
    expect([
      for (var index = 0; index < discoveryCategories.length; index++)
        if (find.byKey(Key('discovery-dot-$index')).evaluate().isNotEmpty)
          index,
    ], hasLength(5));
    await tester.tap(find.byKey(const Key('discovery-dot-4')));
    await tester.pumpAndSettle();
    expect(find.text('Duets'), findsOneWidget);
    await tester.tap(find.byKey(const Key('discovery-dot-5')));
    await tester.pumpAndSettle();
    expect(find.text('80s & 90s Classics'), findsOneWidget);
    expect(find.byKey(const Key('discovery-dot-7')), findsOneWidget);
    await tester.tap(find.byKey(const Key('discovery-dot-7')));
    await tester.pumpAndSettle();
    expect(find.text('Christmas Favorites'), findsOneWidget);
    expect(find.byKey(const Key('discovery-dot-0')), findsNothing);
    expect([
      for (var index = 0; index < discoveryCategories.length; index++)
        if (find.byKey(Key('discovery-dot-$index')).evaluate().isNotEmpty)
          index,
    ], hasLength(5));
    final active = find.descendant(
      of: find.byKey(const Key('discovery-dot-7')),
      matching: find.byType(AnimatedContainer),
    );
    expect(tester.getSize(active).width, 18);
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
    final active = find.descendant(
      of: find.byKey(const Key('discovery-dot-2')),
      matching: find.byType(AnimatedContainer),
    );
    expect(tester.getSize(active).width, 18);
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
    await tester.tap(find.byTooltip('Close queue'));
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
    await tester.tap(find.byTooltip('Close search'));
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
    await tester.tap(find.text('Add to queue'));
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

  testWidgets('online category uses music-note rows, rotates, and searches', (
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
    expect(find.byIcon(Icons.music_note_rounded), findsNWidgets(5));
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
    await tester.tap(find.byTooltip('Save to Favorites').first);
    await tester.pumpAndSettle();
    expect((await library.favorites()).single.metadataFetchedAtMs,
      online.fetchedAt.millisecondsSinceEpoch);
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
    expect(find.text('SONGBOOK'), findsNothing);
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
    expect(find.text('SONGBOOK'), findsNothing);
    expect(find.text('Totoy Bibo'), findsOneWidget);
    await tapDot(2);
    await tapDot(1);
    expect(find.text('ONLINE'), findsNothing);
  });

  testWidgets('Discover opens the compact My Library with both sections', (tester) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      sharedSession: session, discoveryAccess: _Discovery(), searchAccess: _Search(),
      openLibraryStore: () async => _MemoryLibrary(),
    )));
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('my_library_entry'));
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Recently Played'), findsOneWidget);
    expect(find.text('No favorites yet'), findsOneWidget);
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
    await tester.drag(find.text('First recent song'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('First recent song'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete_history_p1')));
    await tester.pumpAndSettle();
    expect(find.text('First recent song'), findsNothing);
    expect(find.text('Second recent song'), findsOneWidget);
    expect(store.hidden, {'p1'});
    expect(store.saved.containsKey('video:ki6GPleDNPg'), isTrue);
    expect(find.byTooltip('Save to Favorites'), findsWidgets);
    expect(find.byTooltip('Add to queue'), findsWidgets);
    await tester.tap(find.byTooltip('Save to Favorites').first);
    await tester.pumpAndSettle();
    expect(store.saved.containsKey('video:twotwotwo22'), isTrue);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    await openRecent();
    expect(find.text('First recent song'), findsNothing);
    expect(find.text('Second recent song'), findsOneWidget);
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
      addedAtMs: 1,
    );
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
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
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('A Very Long Song Title That Needs Room Beside Library Actions'),
        findsOneWidget);
      for (final label in ['Add to queue', 'Remove from Favorites']) {
        final target = tester.getRect(find.byTooltip(label));
        expect(target.width, greaterThanOrEqualTo(48));
        expect(target.height, greaterThanOrEqualTo(48));
        expect(target.right, lessThanOrEqualTo(width));
      }
  });
  }

  testWidgets('Discover heart saves and removes a personal favorite', (tester) async {
    final store = _MemoryLibrary();
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(
      initialDiscoveryPage: 1, sharedSession: session,
      discoveryAccess: _Discovery(), searchAccess: _Search(),
      openLibraryStore: () async => store,
    )));
    await tester.pumpAndSettle();
    final heart = find.byKey(const Key('discover-favorite-real-source-id'));
    await tester.ensureVisible(heart);
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect((await store.favorites()).length, 1);
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(await store.favorites(), isEmpty);
  });
}
