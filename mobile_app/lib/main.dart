import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'feasibility/shared_session.dart';
import 'catalog/review_metadata_lifecycle.dart';
import 'my_library.dart';
import 'recently_played_swipe_row.dart';
import 'history_cache_writer.dart';
import 'connection_modal.dart';
import 'qr_scanner_page.dart';
import 'singer_profile.dart';
import 'koke_ui_tokens.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_skeleton.dart';
import 'onboarding.dart';
import 'privacy_legal.dart';
import 'remote_screens.dart';
import 'queue_wait_estimate.dart';
import 'songbook/live_karaoke_search.dart';
import 'songbook/song_display.dart';
import 'songbook/dynamic_discovery.dart';
import 'songbook/recommendation_rotation.dart';
import 'songbook/songbook_modal.dart';
import 'songbook/songbook_repository.dart';
import 'songbook/songbook_song_row.dart';
import 'songbook/song_discovery.dart';
import 'songbook/trending_songs.dart';
import 'songbook/youtube_search_api.dart';

/// Display-only title for queue confirmations; the TV keeps original metadata.
String queueToastSongTitle(String videoTitle, String searchQuery) =>
    songDisplay(videoTitle, searchQuery: searchQuery).title;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KokeThemePreferenceStore? store;
  var initialMode = ThemeMode.dark;
  try {
    store = await SqliteKokeThemePreferenceStore.open();
    initialMode = await store.read();
  } catch (_) {
    // A preferences failure must not prevent karaoke from launching.
  }
  runApp(KokeApp(initialMode: initialMode, themeStore: store));
}

class KokeApp extends StatefulWidget {
  const KokeApp({
    super.key,
    this.initialMode = ThemeMode.dark,
    this.themeStore,
    this.legalStore,
    this.onboardingStore,
    this.homeBuilder,
  });

  final ThemeMode initialMode;
  final KokeThemePreferenceStore? themeStore;
  final LegalConsentStore? legalStore;
  final OnboardingStore? onboardingStore;
  @visibleForTesting
  final WidgetBuilder? homeBuilder;

  @override
  State<KokeApp> createState() => _KokeAppState();
}

class _KokeAppState extends State<KokeApp> {
  late ThemeMode mode = widget.initialMode;
  late final LegalConsentStore legalStore = widget.legalStore ?? AndroidLegalConsentStore();
  late final OnboardingStore onboardingStore =
      widget.onboardingStore ?? const AndroidOnboardingStore();
  late final Future<bool> firstLaunchOnboarding;
  bool onboardingPending = false;
  bool legalLoading = true;
  bool legalAccepted = false;
  bool legalLoadError = false;
  Future<void> pendingThemeWrite = Future.value();

  @override
  void initState() {
    super.initState();
    firstLaunchOnboarding = claimOnboardingForLaunch();
    loadLegalAgreement();
  }

  Future<bool?> loadLegalAgreement() async {
    try {
      final version = await legalStore.readVersion();
      final accepted = version == legalPolicyVersion;
      final pending = await firstLaunchOnboarding;
      if (mounted) {
        setState(() {
          legalAccepted = accepted;
          onboardingPending = pending;
          legalLoading = false;
          legalLoadError = false;
        });
      }
      return accepted;
    } catch (_) {
      if (mounted) setState(() { legalLoading = false; legalLoadError = true; });
      return null;
    }
  }

  Future<bool> claimOnboardingForLaunch() async {
    try {
      return await onboardingStore.claimFirstLaunch();
    } catch (_) {
      // A local tutorial preference failure must not block legal consent.
      return false;
    }
  }

  Future<void> finishOnboarding(OnboardingOutcome outcome) async {
    await onboardingStore.complete(outcome);
    if (mounted) setState(() => onboardingPending = false);
  }

  Future<void> acceptLegalAgreement() async {
    await legalStore.acceptVersion(legalPolicyVersion);
    if (mounted) {
      setState(() { legalAccepted = true; legalLoadError = false; });
    }
  }

  void toggleTheme() {
    final next = mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => mode = next);
    if (widget.themeStore case final store?) {
      pendingThemeWrite = pendingThemeWrite
          .catchError((Object _) {})
          .then((_) => store.write(next).catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    if (widget.themeStore case final store?) {
      unawaited(
        pendingThemeWrite.catchError((Object _) {}).then((_) => store.close()),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'K-OKE',
    debugShowCheckedModeBanner: false,
    theme: KokeThemes.light,
    darkTheme: KokeThemes.dark,
    themeMode: mode,
    themeAnimationDuration:
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations
        ? Duration.zero
        : KokeMotion.medium,
    home: legalLoading
        ? const KokeHomeSkeleton()
        : legalAccepted
            ? onboardingPending
                ? OnboardingScreen(onFinish: finishOnboarding)
                : (widget.homeBuilder?.call(context) ??
                    HomeScreen(onToggleTheme: toggleTheme))
            : LegalConsentGate(
                onAccepted: acceptLegalAgreement,
                onRetry: loadLegalAgreement,
                loadError: legalLoadError,
              ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.openSongbookRepository,
    this.searchAccess,
    this.sharedSession,
    this.discoveryAccess,
    this.trendingSongsAccess,
    this.dynamicDiscoveryAccess,
    this.openLibraryStore,
    this.initialDiscoveryPage = 0,
    this.onToggleTheme,
  });

  final Future<SongbookReader> Function()? openSongbookRepository;
  final LiveKaraokeAccess? searchAccess;
  final SharedSessionConnection? sharedSession;
  final DiscoveryReader? discoveryAccess;
  final TrendingSongsAccess? trendingSongsAccess;
  final DynamicDiscoveryAccess? dynamicDiscoveryAccess;
  final Future<MyLibraryAccess> Function()? openLibraryStore;
  @visibleForTesting
  final int initialDiscoveryPage;
  final VoidCallback? onToggleTheme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  KokeColors get colors => KokeColors.of(context);
  Color get panel => colors.surface;
  Color get highlight => colors.highlight;
  late final session = widget.sharedSession ?? SharedSessionConnection();
  late final durationCache = QueueDurationCache();
  late final search =
      widget.searchAccess ??
      LiveKaraokeSearch(
        searchApi: YouTubeSearchApi(),
        durationCache: durationCache,
      );
  final query = TextEditingController();
  final searchFocus = FocusNode();
  late final Future<DiscoveryReader> discoveryFuture =
      widget.discoveryAccess != null
      ? Future.value(widget.discoveryAccess!)
      : DiscoveryRepository.open();
  late final Future<TrendingSongsAccess> trendingFuture =
      widget.trendingSongsAccess != null
      ? Future.value(widget.trendingSongsAccess!)
      : TrendingSongsRepository.open();
  late final Future<DynamicDiscoveryAccess> dynamicFuture =
      widget.dynamicDiscoveryAccess != null
      ? Future.value(widget.dynamicDiscoveryAccess!)
      : DynamicDiscoveryRepository.open();
  late final Future<RecommendationRotationStore> rotationFuture =
      RecommendationRotationStore.open().catchError(
        (Object _) => RecommendationRotationStore.memory(),
      );
  RecommendationRotationStore? rotationStore;
  final Random trendingRandom = Random();
  List<TrendingSong> trendingPool = const [];
  List<TrendingSong> visibleTrendingSongs = const [];
  final Map<String, List<TrendingSong>> onlineCategoryPools = {};
  final Map<String, DateTime> onlineCategoryLastCheck = {};
  final Map<String, List<SongbookEntry>> fallbackPools = {};
  final Map<String, List<TrendingSong>> initialOnlineSelections = {};
  final Set<String> firstAppearancePending = {};
  final Map<String, RecommendationSource?> selectedSource = {};
  bool trendingLoaded = false;
  List<TrendingSong> visibleOnlineSongs = const [];
  DateTime? trendingFetchedAt;
  bool trendingLoading = false;
  bool trendingUnavailable = false;
  Map<String, List<SongbookEntry>> featuredSongs = const {};
  bool discoveryLoading = true;
  String? discoveryError;
  late int discoveryPage = widget.initialDiscoveryPage;
  int discoverySlideDirection = 1;
  double discoveryDragOffset = 0;
  static const discoveryRotationInterval = Duration(seconds: 5);
  Timer? discoveryTimer;
  bool discoveryDragging = false;
  bool discoveryForeground = true;
  int coveredHomeRoutes = 0;
  String? selectedSuggestionId;
  SongbookEntry? selectedSongbookEntry;
  List<LiveKaraokeResult> results = const [];
  String? searchError;
  bool searching = false;
  bool searchOpen = false;
  String? activeSearchQuery;
  bool commandBusy = false;
  bool nicknamePromptOpen = false;
  int searchGeneration = 0;
  String? awaitingAutoplayId;
  List<LibraryFavorite> favorites = const [];
  bool favoritesLoading = true;
  bool favoritesError = false;
  bool cachedHistoryLoading = false;
  bool cachedHistoryError = false;
  final ValueNotifier<int> libraryUpdates = ValueNotifier(0);
  late final Future<MyLibraryAccess> libraryStoreFuture =
      widget.openLibraryStore?.call() ?? MyLibraryStore.open();
  ReviewMetadataLifecycle? reviewMetadataLifecycle;

  Future<void> maintainReviewMetadata() async {
    final store = await libraryStoreFuture;
    if (store is! MyLibraryStore) return;
    reviewMetadataLifecycle ??= ReviewMetadataLifecycle(
      store.db,
      apiKey: const String.fromEnvironment('YOUTUBE_API_KEY'),
    );
    await reviewMetadataLifecycle!.run();
  }

  Future<void> clearLocalLibraryForLegal() async {
    final store = await libraryStoreFuture;
    if (store is! MyLibraryStore) {
      throw StateError('Local library storage is unavailable');
    }
    localLibraryDeletionInProgress = true;
    cachedHistoryKey = null;
    hiddenHistoryKey = null;
    final oldWriter = historyCacheWriter;
    try {
      await oldWriter.stopAndDrain();
      await store.clearLocalLibrary();
    } finally {
      if (mounted) historyCacheWriter = HistoryCacheWriter(() => libraryStoreFuture);
      localLibraryDeletionInProgress = false;
    }
    if (!mounted) return;
    setState(() {
      favorites = const [];
      hiddenHistory = {};
      cachedHistoryKey = null;
      hiddenHistoryKey = null;
    });
    libraryUpdates.value++;
  }

  String? cachedHistoryKey;
  String? hiddenHistoryKey;
  Set<String> hiddenHistory = {};
  bool localLibraryDeletionInProgress = false;
  late HistoryCacheWriter historyCacheWriter = HistoryCacheWriter(
    () => libraryStoreFuture,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session.addListener(onAutoplayChanged);
    session.addListener(maybeRequestNickname);
    session.addListener(syncLibraryHistory);
    syncLibraryHistory();
    unawaited(maintainReviewMetadata().catchError((Object _) {}));
    unawaited(loadFavorites());
    unawaited(loadDiscovery());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(loadTrendingSongs());
    });
    if (widget.sharedSession == null) {
      unawaited(session.restore().catchError((Object _) {}));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    restartDiscoveryTimer();
  }

  void restartDiscoveryTimer() {
    discoveryTimer?.cancel();
    discoveryTimer = null;
    if (!mounted ||
        !discoveryForeground ||
        coveredHomeRoutes > 0 ||
        searchOpen ||
        discoveryDragging ||
        discoveryCategories.length < 2 ||
        KokeMotion.reduced(context)) {
      return;
    }
    discoveryTimer = Timer(discoveryRotationInterval, () {
      discoveryTimer = null;
      if (!mounted || !discoveryForeground || discoveryDragging) return;
      setState(() {
        discoverySlideDirection = 1;
        discoveryPage = (discoveryPage + 1) % discoveryCategories.length;
      });
      onDiscoveryPageChanged();
      restartDiscoveryTimer();
    });
  }

  List<TrendingSong> chooseOnlineSongs(
    DiscoveryCategory category,
    List<TrendingSong> pool,
  ) {
    if (rotationStore == null) {
      return selectTrendingSongs(pool, const {}, trendingRandom);
    }
    return rotationStore!.select(category.name, [
      for (var index = 0; index < pool.length; index++)
        RecommendationOption(
          value: pool[index],
          id: pool[index].videoId,
          songKey: trendingSongKey(pool[index]),
          popularity: 1 + 3 * (pool.length - index) / pool.length,
        ),
    ], recommendationSource: RecommendationSource.online);
  }

  List<SongbookEntry> chooseFallbackSongs(
    DiscoveryCategory category,
    List<SongbookEntry> pool,
  ) {
    if (rotationStore == null) return pool.take(5).toList();
    final tiers = {for (final pick in category.picks) pick.id: pick.tier};
    return rotationStore!.select(category.name, [
      for (final entry in pool)
        RecommendationOption(
          value: entry,
          id: entry.id,
          songKey:
              '${normalizeSongbookText(entry.title)}|${normalizeSongbookText(entry.artist)}',
          popularity: switch (tiers[entry.id]) {
            DiscoveryTier.popular => 4,
            DiscoveryTier.curated => 2.5,
            _ => 1,
          },
          relevance:
              category.sourceCategory == null ||
                  entry.category == category.sourceCategory
              ? 1.5
              : 1,
        ),
    ]);
  }

  RecommendationSource? availableSource(DiscoveryCategory category) =>
      rotationStore?.chooseSource(
        category.name,
        onlineAvailable: category.isDynamic
            ? trendingPool.isNotEmpty
            : (onlineCategoryPools[category.name]?.isNotEmpty ?? false),
        songbookAvailable: (fallbackPools[category.name]?.isNotEmpty ?? false),
      );

  void selectInitialTrending() {
    const name = 'Trending Now';
    if (!trendingLoaded || selectedSource.containsKey(name)) return;
    final category = discoveryCategories.first;
    final source = availableSource(category);
    if (source == null) return;
    selectedSource[name] = source;
    if (source == RecommendationSource.online) {
      visibleTrendingSongs = chooseOnlineSongs(category, trendingPool);
    } else {
      featuredSongs = {
        ...featuredSongs,
        name: chooseFallbackSongs(category, fallbackPools[name] ?? const []),
      };
    }
    if (discoveryPage != 0) firstAppearancePending.add(name);
  }

  void onDiscoveryPageChanged() {
    final category = discoveryCategories[discoveryPage];
    if (category.isDynamic &&
        trendingFetchedAt != null &&
        DateTime.now().difference(trendingFetchedAt!) >=
            trendingMaximumRetention) {
      trendingPool = const [];
      trendingFetchedAt = null;
    }
    final first = firstAppearancePending.remove(category.name);
    final source = first
        ? selectedSource[category.name]
        : availableSource(category);
    setState(() {
      selectedSource[category.name] = source;
      if (category.isDynamic) {
        if (source == RecommendationSource.online) {
          visibleTrendingSongs = first && visibleTrendingSongs.isNotEmpty
              ? visibleTrendingSongs
              : chooseOnlineSongs(category, trendingPool);
        } else if (source == RecommendationSource.songbook && !first) {
          featuredSongs = {
            ...featuredSongs,
            category.name: chooseFallbackSongs(
              category,
              fallbackPools[category.name] ?? const [],
            ),
          };
          visibleTrendingSongs = const [];
        }
      } else if (source == RecommendationSource.online) {
        visibleOnlineSongs = first
            ? initialOnlineSelections.remove(category.name) ??
                  chooseOnlineSongs(
                    category,
                    onlineCategoryPools[category.name] ?? const [],
                  )
            : chooseOnlineSongs(
                category,
                onlineCategoryPools[category.name] ?? const [],
              );
      } else {
        visibleOnlineSongs = const [];
        if (!first) {
          featuredSongs = {
            ...featuredSongs,
            category.name: chooseFallbackSongs(
              category,
              fallbackPools[category.name] ?? const [],
            ),
          };
        }
      }
    });
    if (category.isDynamic) {
      unawaited(loadTrendingSongs());
    } else {
      unawaited(loadOnlineCategory(category));
    }
  }

  Future<void> loadOnlineCategory(DiscoveryCategory category) async {
    final now = DateTime.now();
    final lastCheck = onlineCategoryLastCheck[category.name];
    // Carousel visits can be seconds apart; populated pools are already
    // cached by the repository for 72 hours.
    if (lastCheck != null &&
        !now.isBefore(lastCheck) &&
        now.difference(lastCheck) < const Duration(minutes: 5)) {
      return;
    }
    try {
      final snapshot = await (await dynamicFuture).load(category);
      if (mounted) {
        onlineCategoryPools[category.name] = snapshot.songs;
        if (snapshot.songs.isNotEmpty && !snapshot.unavailable) {
          onlineCategoryLastCheck[category.name] = DateTime.now();
        }
      }
    } catch (_) {
      // The existing offline Songbook picks remain available.
    }
  }

  Future<void> loadTrendingSongs() async {
    if (trendingLoading) return;
    final now = DateTime.now();
    if (trendingLoaded &&
        !trendingUnavailable &&
        trendingFetchedAt != null &&
        !now.isBefore(trendingFetchedAt!) &&
        now.difference(trendingFetchedAt!) < trendingCacheLifetime) {
      return;
    }
    setState(() => trendingLoading = true);
    try {
      final snapshot = await (await trendingFuture).load();
      rotationStore ??= await rotationFuture;
      if (!mounted) return;
      setState(() {
        trendingPool = snapshot.songs;
        trendingFetchedAt = snapshot.updatedAt;
        trendingUnavailable = snapshot.unavailable;
        trendingLoaded = true;
        selectInitialTrending();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          trendingUnavailable = true;
          trendingLoaded = true;
          selectInitialTrending();
        });
      }
    } finally {
      if (mounted) setState(() => trendingLoading = false);
    }
  }

  void chooseTrendingSong(TrendingSong song) {
    query.text = '${song.title} ${song.artist}'.trim();
    openSearch();
    unawaited(searchKaraoke(query.text));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    discoveryForeground = state == AppLifecycleState.resumed;
    if (discoveryForeground) {
      restartDiscoveryTimer();
      unawaited(maintainReviewMetadata().catchError((Object _) {}));
    } else {
      discoveryTimer?.cancel();
      discoveryTimer = null;
    }
    if (state == AppLifecycleState.resumed &&
        session.credential != null &&
        session.state != 'joined') {
      unawaited(session.retry().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(onAutoplayChanged);
    session.removeListener(maybeRequestNickname);
    session.removeListener(syncLibraryHistory);
    libraryUpdates.dispose();
    historyCacheWriter.dispose();
    discoveryTimer?.cancel();
    query.dispose();
    searchFocus.dispose();
    if (widget.discoveryAccess == null) {
      unawaited(
        discoveryFuture
            .then((value) => value.close())
            .catchError((Object _) {}),
      );
    }
    if (widget.trendingSongsAccess == null) {
      unawaited(
        trendingFuture.then((value) => value.close()).catchError((Object _) {}),
      );
    }
    if (widget.dynamicDiscoveryAccess == null) {
      unawaited(
        dynamicFuture.then((value) => value.close()).catchError((Object _) {}),
      );
    }
    unawaited(
      rotationFuture.then((value) => value.close()).catchError((Object _) {}),
    );
    if (widget.sharedSession == null) session.dispose();
    super.dispose();
  }

  void notice(
    String message, {
    KokeNoticeTone tone = KokeNoticeTone.info,
    bool singleLine = false,
  }) {
    KokeNotice.show(
      context,
      content: Text(
        message,
        maxLines: singleLine ? 1 : 2,
        softWrap: !singleLine,
        overflow: TextOverflow.ellipsis,
      ),
      tone: tone,
    );
  }

  Future<void> loadFavorites() async {
    if (mounted) {
      setState(() {
        favoritesLoading = true;
        favoritesError = false;
      });
    }
    try {
      await maintainReviewMetadata();
      final loaded = await (await libraryStoreFuture).favorites();
      if (mounted) setState(() => favorites = loaded);
    } catch (_) {
      if (mounted) setState(() => favoritesError = true);
    } finally {
      if (mounted) {
        setState(() => favoritesLoading = false);
        libraryUpdates.value++;
      }
    }
  }

  Future<void> toggleFavorite(LibraryFavorite song) async {
    try {
      final store = await libraryStoreFuture;
      final existing = favorites
          .where(
            (item) => song.videoId.isNotEmpty
                ? item.videoId == song.videoId
                : item.key == song.key,
          )
          .firstOrNull;
      final removing = existing != null;
      if (removing) {
        await store.removeFavorite(existing.key);
      } else {
        await store.saveFavorite(song);
      }
      await loadFavorites();
      if (mounted) {
        notice(
          removing ? 'Removed from Favorites' : 'Saved to Favorites',
          tone: KokeNoticeTone.info,
          singleLine: true,
        );
      }
    } catch (_) {
      if (mounted) {
        notice('Unable to update Favorites', tone: KokeNoticeTone.error);
      }
    }
  }

  void syncLibraryHistory() {
    if (localLibraryDeletionInProgress) return;
    final credential = session.credential;
    if (credential == null) return;
    final key = '${credential.tvId}|${credential.sessionId}';
    if (cachedHistoryKey != key) {
      cachedHistoryKey = key;
      hiddenHistoryKey = null;
      hiddenHistory = {};
      unawaited(loadCachedHistory(credential.tvId, credential.sessionId));
    }
    if (session.historySynchronized &&
        session.historySessionId == credential.sessionId) {
      historyCacheWriter.submit(
        credential.tvId,
        credential.sessionId,
        session.historyRevision,
        session.recentHistory,
      );
    }
  }

  Future<void> loadCachedHistory(String tvId, String sessionId) async {
    final key = '$tvId|$sessionId';
    cachedHistoryLoading = true;
    cachedHistoryError = false;
    if (mounted) libraryUpdates.value++;
    try {
      await maintainReviewMetadata();
      final store = await libraryStoreFuture;
      final hidden = await store.hiddenTvHistory(tvId, sessionId);
      if (mounted && cachedHistoryKey == key) {
        hiddenHistory = hidden;
        hiddenHistoryKey = key;
        libraryUpdates.value++;
      }
      final cached = await store.cachedTvHistory(tvId, sessionId);
      if (mounted && cachedHistoryKey == key) {
        session.showCachedHistory(tvId, sessionId, cached);
      }
    } catch (_) {
      if (mounted && cachedHistoryKey == key) cachedHistoryError = true;
    } finally {
      if (mounted && cachedHistoryKey == key) {
        cachedHistoryLoading = false;
        libraryUpdates.value++;
      }
    }
  }

  Future<void> deleteRecentHistory(SharedPlayedSong song) async {
    final credential = session.credential;
    if (credential == null) return;
    final key = '${credential.tvId}|${credential.sessionId}';
    if (cachedHistoryKey != key || hiddenHistoryKey != key) return;
    hiddenHistory = {...hiddenHistory, song.playbackId};
    libraryUpdates.value++;
    try {
      await (await libraryStoreFuture).hideTvHistory(
        credential.tvId,
        credential.sessionId,
        song.playbackId,
      );
      if (mounted) {
        notice('Removed from Recently Played', tone: KokeNoticeTone.info);
      }
    } catch (_) {
      if (mounted && cachedHistoryKey == key) {
        hiddenHistory = {...hiddenHistory}..remove(song.playbackId);
        libraryUpdates.value++;
        notice('Unable to remove recent song', tone: KokeNoticeTone.error);
      }
    }
  }

  void onAutoplayChanged() {
    final awaiting = awaitingAutoplayId;
    if (!mounted || awaiting == null) return;
    final current = session.playback;
    if (session.state != 'joined') {
      awaitingAutoplayId = null;
      notice('TV disconnected before playback', tone: KokeNoticeTone.warning);
    } else if (current.playbackId != awaiting) {
      if (current.playbackId != null || current.status == 'idle') {
        awaitingAutoplayId = null;
      }
    } else if (current.status == 'playing') {
      awaitingAutoplayId = null;
      notice('Playing now', tone: KokeNoticeTone.success);
    } else if (current.status == 'error' ||
        current.status == 'autoplay_blocked' ||
        current.status == 'interrupted') {
      awaitingAutoplayId = null;
      notice(
        current.status == 'autoplay_blocked'
            ? 'Start playback using the TV player'
            : 'Playback unavailable; press Play to retry',
        tone: KokeNoticeTone.warning,
      );
    }
  }

  void queueNotice(String title, {required bool added, String? reason}) {
    final errorDetail = reason?.contains('queue_full') == true
        ? 'Queue is full'
        : reason?.contains('unavailable') == true ||
              reason?.contains('eligible') == true
        ? 'Video unavailable on TV'
        : 'Check the TV connection';
    KokeNotice.showMessage(
      context,
      tone: added ? KokeNoticeTone.success : KokeNoticeTone.error,
      title: added ? 'Added to queue' : 'Could not update queue',
      detail: added ? title : errorDetail,
      detailMaxLines: added ? 4 : 2,
    );
  }

  Future<void> loadDiscovery() async {
    if (mounted && featuredSongs.values.every((songs) => songs.isEmpty)) {
      setState(() {
        discoveryLoading = true;
        discoveryError = null;
      });
    }
    try {
      final reader = await discoveryFuture;
      rotationStore ??= await rotationFuture;
      final pages = await reader.recommendationsForLaunch();
      final categories = discoveryCategories
          .where((item) => !item.isDynamic)
          .toList();
      final fullPools = await Future.wait([
        for (final category in categories)
          reader
              .featured(category)
              .catchError(
                (Object _) => pages[category.name] ?? const <SongbookEntry>[],
              ),
      ]);
      final fallbacks = <String, List<SongbookEntry>>{};
      for (var index = 0; index < categories.length; index++) {
        final category = categories[index];
        final launchPicks = pages[category.name] ?? const <SongbookEntry>[];
        fallbacks[category.name] = fullPools[index].length >= launchPicks.length
            ? fullPools[index]
            : launchPicks;
      }

      // Trending fallback is explicitly curated; ordinary catalog rows are
      // never presented as evidence of current chart popularity.
      final curatedTrendingIds = <String>{
        for (final category in categories.where(
          (item) =>
              item.name == 'OPM Favorites' || item.name == 'International Hits',
        ))
          for (final pick in category.picks)
            if (pick.tier != DiscoveryTier.discovery) pick.id,
      };
      final curatedTrending = <SongbookEntry>[];
      final curatedSeen = <String>{};
      for (final category in categories.where(
        (item) =>
            item.name == 'OPM Favorites' || item.name == 'International Hits',
      )) {
        for (final song
            in fallbacks[category.name] ?? const <SongbookEntry>[]) {
          if (curatedTrendingIds.contains(song.id) &&
              curatedSeen.add(song.id)) {
            curatedTrending.add(song);
          }
        }
      }
      fallbacks['Trending Now'] = curatedTrending;

      // Read existing metadata only. Category appearances own the 72-hour
      // refresh and bounded daily API budget.
      final cached = <String, List<TrendingSong>>{};
      try {
        final dynamic = await dynamicFuture;
        for (final category in categories) {
          final pool = await dynamic.cached(category);
          if (pool.isNotEmpty) cached[category.name] = pool;
        }
      } catch (_) {
        // Offline Songbook picks remain available.
      }
      if (!mounted) return;
      final firstFallback = <String, List<SongbookEntry>>{};
      final firstOnline = <String, List<TrendingSong>>{};
      for (final category in categories) {
        final online = cached[category.name];
        final source = rotationStore!.chooseSource(
          category.name,
          onlineAvailable: online?.isNotEmpty ?? false,
          songbookAvailable: fallbacks[category.name]!.isNotEmpty,
        );
        selectedSource[category.name] = source;
        if (source == RecommendationSource.online) {
          firstOnline[category.name] = chooseOnlineSongs(category, online!);
        } else if (source == RecommendationSource.songbook) {
          firstFallback[category.name] = chooseFallbackSongs(
            category,
            (pages[category.name]?.isNotEmpty ?? false)
                ? pages[category.name]!
                : fallbacks[category.name]!,
          );
        }
      }
      setState(() {
        fallbackPools.addAll(fallbacks);
        onlineCategoryPools.addAll(cached);
        initialOnlineSelections.addAll(firstOnline);
        featuredSongs = {...pages, ...firstFallback};
        final current = discoveryCategories[discoveryPage];
        for (final category in categories) {
          if (category.name != current.name) {
            firstAppearancePending.add(category.name);
          }
        }
        if (!current.isDynamic) {
          visibleOnlineSongs =
              initialOnlineSelections.remove(current.name) ?? const [];
        }
        selectInitialTrending();
        discoveryError = null;
        discoveryLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          discoveryError = 'Discovery is unavailable offline.';
          discoveryLoading = false;
        });
      }
    }
  }

  Future<void> chooseSuggestedSong(SongbookEntry entry) async {
    session.markUserActivity();
    selectedSuggestionId = entry.id;
    selectedSongbookEntry = entry;
    query.text = songbookKaraokeSearchText(entry);
    openSearch();
    unawaited(searchKaraoke(query.text));
    try {
      final reader = await discoveryFuture;
      await reader.recordSelection(entry.id);
    } catch (_) {
      /* Discovery counts must never block search. */
    }
  }

  LibraryFavorite songbookFavorite(SongbookEntry song) => LibraryFavorite(
    key: 'songbook:${song.id}',
    sourceId: song.id,
    title: song.title,
    artist: song.artist,
    addedAtMs: DateTime.now().millisecondsSinceEpoch,
  );

  LibraryFavorite trendingFavorite(TrendingSong song, DateTime? fetchedAt) =>
      LibraryFavorite(
        key: 'video:${song.videoId}',
        sourceId: song.videoId,
        videoId: song.videoId,
        title: song.title,
        artist: song.artist,
        metadataFetchedAtMs: fetchedAt?.toUtc().millisecondsSinceEpoch ?? 0,
        addedAtMs: DateTime.now().millisecondsSinceEpoch,
      );

  Future<void> toggleOnlineFavorite(
    TrendingSong song,
    DiscoveryCategory category,
  ) async {
    DateTime? fetchedAt = category.isDynamic ? trendingFetchedAt : null;
    if (!category.isDynamic) {
      try {
        fetchedAt = await (await dynamicFuture).cachedUpdatedAt(category);
      } catch (_) {
        // An unknown retrieval time must not be replaced by the current time.
      }
    }
    await toggleFavorite(trendingFavorite(song, fetchedAt));
  }

  LibraryFavorite searchFavorite(LiveKaraokeResult result) => LibraryFavorite(
    key: 'video:${result.videoId}',
    videoId: result.videoId,
    title: queueToastSongTitle(result.title, result.searchQuery),
    channel: result.channelTitle,
    queueTitle: result.title,
    thumbnailUrl: result.thumbnailUrl ?? '',
    metadataFetchedAtMs: result.checkedAt.toUtc().millisecondsSinceEpoch,
    addedAtMs: DateTime.now().millisecondsSinceEpoch,
  );

  bool isFavorite(String key) => key.startsWith('video:')
      ? favorites.any((item) => item.videoId == key.substring(6))
      : favorites.any((item) => item.key == key);

  Future<void> queueLibraryVideo(
    String videoId,
    String title,
    String channel, {
    String? displayTitle,
    String displayArtist = '',
  }) async {
    if (!session.canWrite) {
      notice('Connect to your TV to add songs', tone: KokeNoticeTone.warning);
      return;
    }
    if (session.nickname == null) {
      await requestNickname();
      return;
    }
    final display = songDisplay(
      displayTitle ?? title,
      artist: displayArtist,
      channel: channel,
    );
    if (!await confirmAddToQueue(display.title, artist: display.artist) ||
        !mounted) {
      return;
    }
    unawaited(
      runCommand(
        () => session.addVideo(videoId, title, channel),
        queueSongTitle: displayTitle ?? title,
      ),
    );
  }

  void searchLibrarySong(String title, String artist) {
    selectedSongbookEntry = null;
    query.text = '$title $artist'.trim();
    openSearch();
    unawaited(searchKaraoke(query.text));
  }

  Future<void> openMyLibrary() async {
    session.markUserActivity();
    final openHistoryAction = ValueNotifier<String?>(null);
    try {
      await showHomeModal<void>(
        (dialog) => StatefulBuilder(
          builder: (dialog, refresh) => Dialog.fullscreen(
            child: Scaffold(
              backgroundColor: colors.background,
              appBar: AppBar(
                toolbarHeight: KokeType.toolbarHeight(dialog),
                title: const Text('My Library'),
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(dialog).pop(),
                ),
              ),
              body: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      tabs: [
                        Tab(text: 'Favorites'),
                        Tab(text: 'Recently Played'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          ValueListenableBuilder<int>(
                            valueListenable: libraryUpdates,
                            builder: (context, value, child) =>
                                favoritesLoading && favorites.isEmpty
                                ? ListView(
                                    padding: EdgeInsets.zero,
                                    children: const [
                                      KokeSkeletonRows(count: 4, kind: KokeSkeletonKind.library),
                                    ],
                                  )
                                : favoritesError && favorites.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Favorites could not be loaded.',
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              unawaited(loadFavorites()),
                                          child: const Text('Retry'),
                                        ),
                                      ],
                                    ),
                                  )
                                : favorites.isEmpty
                                ? Center(
                                    child: Text(
                                      'No favorites yet',
                                      style: TextStyle(color: colors.muted),
                                    ),
                                  )
                                : KokeContentFade(child: ListView.builder(
                                    itemCount: favorites.length,
                                    itemBuilder: (context, index) {
                                      final song = favorites[index];
                                      return ListTile(
                                        leading: song.thumbnailUrl.isEmpty
                                            ? Icon(
                                                Icons.favorite,
                                                color: colors.cyan,
                                              )
                                            : Image.network(
                                                song.thumbnailUrl,
                                                width: 48,
                                                height: 48,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) => Icon(
                                                  Icons.favorite,
                                                  color: colors.cyan,
                                                ),
                                              ),
                                        title: Text(
                                          song.title.isEmpty
                                              ? 'Unavailable video'
                                              : song.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(dialog).textTheme.titleMedium,
                                        ),
                                        subtitle: song.artist.isEmpty
                                            ? null
                                            : Text(
                                                song.artist,
                                                style: Theme.of(dialog).textTheme.bodySmall,
                                              ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: 'Add to queue',
                                              icon: const Icon(
                                                Icons.queue_music,
                                              ),
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                    width: 48,
                                                    height: 48,
                                                  ),
                                              onPressed: () {
                                                Navigator.of(dialog).pop();
                                                if (song.title.isEmpty) {
                                                  openSearch();
                                                  return;
                                                }
                                                if (song.videoId.isNotEmpty &&
                                                    song
                                                        .queueTitle
                                                        .isNotEmpty &&
                                                    song.channel.isNotEmpty) {
                                                  unawaited(
                                                    queueLibraryVideo(
                                                      song.videoId,
                                                      song.queueTitle,
                                                      song.channel,
                                                      displayTitle: song.title,
                                                      displayArtist:
                                                          song.artist,
                                                    ),
                                                  );
                                                } else {
                                                  searchLibrarySong(
                                                    song.title,
                                                    song.artist,
                                                  );
                                                }
                                              },
                                            ),
                                            IconButton(
                                              tooltip: 'Remove from Favorites',
                                              icon: Icon(
                                                Icons.favorite,
                                                color: colors.cyan,
                                              ),
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                    width: 48,
                                                    height: 48,
                                                  ),
                                              onPressed: () async {
                                                await toggleFavorite(song);
                                                if (dialog.mounted) {
                                                  refresh(() {});
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  )),
                          ),
                          AnimatedBuilder(
                            animation: Listenable.merge([
                              session,
                              libraryUpdates,
                            ]),
                            builder: (context, _) {
                              final credential = session.credential;
                              final historyKey = credential == null
                                  ? null
                                  : '${credential.tvId}|${credential.sessionId}';
                              final loadingHidden =
                                  historyKey != null &&
                                  hiddenHistoryKey != historyKey;
                              final history = session.recentHistory
                                  .where(
                                    (song) => !hiddenHistory.contains(
                                      song.playbackId,
                                    ),
                                  )
                                  .toList(growable: false);
                              return Column(
                                children: [
                                  if (!session.historySynchronized)
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(
                                        session.state == 'joined'
                                            ? 'Syncing TV history…'
                                            : 'Showing saved TV history while offline',
                                        style: TextStyle(color: colors.muted),
                                      ),
                                    ),
                                  Expanded(
                                    child: loadingHidden
                                        ? cachedHistoryError || !cachedHistoryLoading
                                              ? Center(
                                                  child: TextButton(
                                                    onPressed: () => unawaited(
                                                      loadCachedHistory(
                                                        credential!.tvId,
                                                        credential.sessionId,
                                                      ),
                                                    ),
                                                    child: const Text(
                                                      'Retry saved history',
                                                    ),
                                                  ),
                                                )
                                              : ListView(
                                                  padding: EdgeInsets.zero,
                                                  children: const [
                                                    KokeSkeletonRows(count: 3, kind: KokeSkeletonKind.library),
                                                  ],
                                                )
                                        : history.isEmpty
                                        ? cachedHistoryLoading &&
                                                  !session.historySynchronized
                                              ? ListView(
                                                  padding: EdgeInsets.zero,
                                                  children: const [
                                                    KokeSkeletonRows(count: 3, kind: KokeSkeletonKind.library),
                                                  ],
                                                )
                                              : Center(
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        cachedHistoryError &&
                                                                session.state !=
                                                                    'joined'
                                                            ? 'Saved TV history could not be loaded.'
                                                            : session.state ==
                                                                      'joined' &&
                                                                  !session
                                                                      .historySynchronized
                                                            ? 'Waiting for TV history'
                                                            : 'No songs played on this TV yet',
                                                        style: TextStyle(
                                                          color: colors.muted,
                                                        ),
                                                      ),
                                                      if (cachedHistoryError &&
                                                          session.state !=
                                                              'joined')
                                                        TextButton(
                                                          onPressed: () {
                                                            final credential =
                                                                session
                                                                    .credential;
                                                            if (credential !=
                                                                null) {
                                                              unawaited(
                                                                loadCachedHistory(
                                                                  credential
                                                                      .tvId,
                                                                  credential
                                                                      .sessionId,
                                                                ),
                                                              );
                                                            }
                                                          },
                                                          child: const Text(
                                                            'Retry',
                                                          ),
                                                        ),
                                                      if (session.state ==
                                                              'joined' &&
                                                          !session
                                                              .historySynchronized)
                                                        TextButton(
                                                          onPressed: session
                                                              .requestHistory,
                                                          child: const Text(
                                                            'Retry',
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                )
                                        : KokeContentFade(child: GestureDetector(
                                            behavior:
                                                HitTestBehavior.translucent,
                                            onTap: () =>
                                                openHistoryAction.value = null,
                                            child: ListView.builder(
                                              itemCount: history.length,
                                              itemBuilder: (context, index) {
                                                final song = history[index];
                                                return RecentlyPlayedSwipeRow(
                                                  key: ValueKey(
                                                    song.playbackId,
                                                  ),
                                                  playbackId: song.playbackId,
                                                  openPlaybackId:
                                                      openHistoryAction,
                                                  onDelete: () {
                                                    openHistoryAction.value =
                                                        null;
                                                    unawaited(
                                                      deleteRecentHistory(song),
                                                    );
                                                  },
                                                  child: ListTile(
                                                    leading: Icon(
                                                      Icons.history,
                                                      color: colors.cyan,
                                                    ),
                                                    title: Text(
                                                      song.title.isEmpty
                                                          ? 'Unavailable video'
                                                          : song.title,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(dialog).textTheme.titleMedium,
                                                    ),
                                                    subtitle: Text(
                                                      [
                                                        if (song
                                                            .artist
                                                            .isNotEmpty)
                                                          song.artist,
                                                        DateTime.fromMillisecondsSinceEpoch(
                                                              song.playedAtMs,
                                                            )
                                                            .toLocal()
                                                            .toString()
                                                            .substring(0, 16),
                                                      ].join(' · '),
                                                      style: Theme.of(dialog).textTheme.bodySmall,
                                                    ),
                                                    trailing: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        IconButton(
                                                          tooltip:
                                                              isFavorite(
                                                                'video:${song.videoId}',
                                                              )
                                                              ? 'Remove from Favorites'
                                                              : 'Save to Favorites',
                                                          constraints:
                                                              const BoxConstraints.tightFor(
                                                                width: 48,
                                                                height: 48,
                                                              ),
                                                          icon: Icon(
                                                            isFavorite(
                                                                  'video:${song.videoId}',
                                                                )
                                                                ? Icons
                                                                      .favorite_rounded
                                                                : Icons
                                                                      .favorite_border_rounded,
                                                            color: colors.cyan,
                                                          ),
                                                          onPressed:
                                                              song
                                                                  .videoId
                                                                  .isEmpty
                                                              ? null
                                                              : () async {
                                                                  await toggleFavorite(
                                                                    LibraryFavorite(
                                                                      key:
                                                                          'video:${song.videoId}',
                                                                      videoId: song
                                                                          .videoId,
                                                                      title: song
                                                                          .title,
                                                                      artist: song
                                                                          .artist,
                                                                      channel: song
                                                                          .channel,
                                                                      queueTitle:
                                                                          song.title,
                                                                      metadataFetchedAtMs:
                                                                          song.metadataFetchedAtMs,
                                                                      addedAtMs:
                                                                          DateTime.now()
                                                                              .millisecondsSinceEpoch,
                                                                    ),
                                                                  );
                                                                  if (dialog
                                                                      .mounted) {
                                                                    refresh(
                                                                      () {},
                                                                    );
                                                                  }
                                                                },
                                                        ),
                                                        IconButton(
                                                          tooltip:
                                                              'Add to queue',
                                                          constraints:
                                                              const BoxConstraints.tightFor(
                                                                width: 48,
                                                                height: 48,
                                                              ),
                                                          icon: const Icon(
                                                            Icons.queue_music,
                                                          ),
                                                          onPressed: () {
                                                            Navigator.of(dialog)
                                                                .pop();
                                                            if (song
                                                                .title
                                                                .isEmpty) {
                                                              openSearch();
                                                              return;
                                                            }
                                                            if (song
                                                                .channel
                                                                .isNotEmpty) {
                                                              unawaited(
                                                                queueLibraryVideo(
                                                                  song.videoId,
                                                                  song.title,
                                                                  song.channel,
                                                                  displayArtist:
                                                                      song.artist,
                                                                ),
                                                              );
                                                            } else {
                                                              searchLibrarySong(
                                                                song.title,
                                                                song.artist,
                                                              );
                                                            }
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          )),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      openHistoryAction.dispose();
    }
  }

  Future<void> searchKaraoke(String raw) async {
    final requested = raw.trim();
    if (searching && requested == activeSearchQuery) return;
    final generation = ++searchGeneration;
    if (requested.isEmpty) {
      setState(() {
        results = const [];
        searchError = 'Enter a song title or artist.';
        searching = false;
        activeSearchQuery = null;
      });
      return;
    }
    session.markUserActivity();
    setState(() {
      searching = true;
      activeSearchQuery = requested;
      searchError = null;
    });
    try {
      final found = await search.search(requested);
      if (!mounted || generation != searchGeneration) return;
      setState(() {
        results = found;
        searchError = found.isEmpty ? 'No karaoke results available.' : null;
      });
    } catch (error) {
      if (!mounted || generation != searchGeneration) return;
      setState(() {
        results = const [];
        searchError = error is YouTubeSearchException
            ? error.message
            : 'Karaoke search is temporarily unavailable.';
      });
    } finally {
      if (mounted && generation == searchGeneration) {
        setState(() {
          searching = false;
          activeSearchQuery = null;
        });
      }
    }
  }

  Future<T?> showHomeModal<T>(WidgetBuilder builder) async {
    coveredHomeRoutes++;
    restartDiscoveryTimer();
    try {
      return await showKokeScreen<T>(context, builder);
    } finally {
      coveredHomeRoutes--;
      if (mounted) restartDiscoveryTimer();
    }
  }

  Future<void> openSongbook({String initialCategory = 'All'}) async {
    session.markUserActivity();
    final entry = await showHomeModal<SongbookEntry>(
      (_) => SongbookModal(
        openRepository: widget.openSongbookRepository,
        initialCategory: initialCategory,
        onUserActivity: session.markUserActivity,
      ),
    );
    if (!mounted || entry == null) return;
    final selection = songbookKaraokeSearchText(entry);
    selectedSuggestionId = null;
    selectedSongbookEntry = entry;
    query.text = selection;
    openSearch();
    unawaited(searchKaraoke(selection));
    notice('Searching: ${entry.title}', singleLine: true);
  }

  Future<void> openRemote() {
    session.markUserActivity();
    return showHomeModal<void>(
      (dialog) => Dialog.fullscreen(
        child: PhoneRemoteScreen(
          session: session,
          onCommand: runCommand,
          onOpenConnection: openConnection,
          onOpenQueue: () => unawaited(
            Navigator.of(dialog).push<void>(
              kokePageRoute(
                dialog,
                (queueRoute) => PhoneQueueScreen(
                  session: session,
                  onCommand: runCommand,
                  onClose: () => Navigator.of(queueRoute).pop(),
                  openRepository:
                      widget.openSongbookRepository ?? SongbookRepository.open,
                  durationCache: durationCache,
                ),
              ),
            ),
          ),
          onClose: () => Navigator.of(dialog).pop(),
        ),
      ),
    );
  }

  Future<void> openQueue() {
    session.markUserActivity();
    return showHomeModal<void>(
      (dialog) => Dialog.fullscreen(
        child: PhoneQueueScreen(
          session: session,
          onCommand: runCommand,
          onClose: () => Navigator.of(dialog).pop(),
          openRepository:
              widget.openSongbookRepository ?? SongbookRepository.open,
          durationCache: durationCache,
        ),
      ),
    );
  }

  Future<void> openConnection() => showHomeModal<void>(
    (dialog) => Dialog.fullscreen(
      child: ConnectionModal(
        session: session,
        onScanQr: () => unawaited(scanQr()),
        onPasteQr: () => unawaited(pasteQr()),
        onReconnect: () => unawaited(session.retry()),
        onEditNickname: () => unawaited(requestNickname(editing: true)),
        onLeave: () => unawaited(
          session.state == 'joined'
              ? session.leave()
              : session.forgetSavedPairingLocally(),
        ),
        onClose: () => Navigator.of(dialog).pop(),
      ),
    ),
  );

  void maybeRequestNickname() {
    if (session.hasAuthoritativeSnapshot &&
        session.nickname == null &&
        !nicknamePromptOpen &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            session.hasAuthoritativeSnapshot &&
            session.nickname == null &&
            !nicknamePromptOpen) {
          unawaited(requestNickname());
        }
      });
    }
  }

  Future<void> requestNickname({bool editing = false}) async {
    if (nicknamePromptOpen || !session.hasAuthoritativeSnapshot) return;
    nicknamePromptOpen = true;
    var suggestion =
        session.nickname ??
        await SingerNicknameStore.read().catchError((Object _) => '');
    String? failureMessage;
    try {
      while (mounted && session.hasAuthoritativeSnapshot) {
        if (!mounted) return;
        var entered = suggestion;
        final selected = await showDialog<String>(
          context: context,
          barrierDismissible: true,
          builder: (dialog) {
            String? validation = failureMessage;
            return StatefulBuilder(
              builder: (context, setDialogState) {
                void submit() {
                  final cleaned = entered.trim().replaceAll(
                    RegExp(r'\s+'),
                    ' ',
                  );
                  if (cleaned.isEmpty || cleaned.length > 20) {
                    setDialogState(
                      () => validation = cleaned.isEmpty
                          ? 'Enter a nickname'
                          : 'Use 20 characters or fewer',
                    );
                    return;
                  }
                  Navigator.pop(dialog, cleaned);
                }

                return AlertDialog(
                  title: Text(
                    editing
                        ? 'Edit singer nickname'
                        : 'What should we call you?',
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!editing) ...[
                        const Text(
                          "Choose a name so everyone knows who's requesting songs.",
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        initialValue: suggestion,
                        autofocus: true,
                        maxLength: 20,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Nickname',
                          errorText: validation,
                        ),
                        onChanged: (value) {
                          entered = value;
                          if (validation != null) {
                            setDialogState(() => validation = null);
                          }
                        },
                        onFieldSubmitted: (_) => submit(),
                      ),
                    ],
                  ),
                  actions: [
                    if (editing)
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('CANCEL'),
                      ),
                    FilledButton(
                      onPressed: submit,
                      child: Text(editing ? 'SAVE' : 'CONTINUE'),
                    ),
                  ],
                );
              },
            );
          },
        );
        if (selected == null) return;
        suggestion = selected.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (suggestion.isEmpty || suggestion.length > 20) continue;
        try {
          final result = await session.updateNickname(suggestion);
          if (result.accepted) {
            await SingerNicknameStore.write(suggestion)
                .catchError((Object _) {});
            return;
          }
          if (!mounted) return;
          failureMessage = result.reason == 'nickname_in_use'
              ? 'That nickname is already in use'
              : 'Could not save nickname. Try again.';
        } catch (_) {
          if (!mounted) return;
          failureMessage = 'Could not save nickname. Try again.';
        }
      }
    } finally {
      nicknamePromptOpen = false;
    }
  }

  Future<bool> confirmAddToQueue(String title, {String artist = ''}) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Add to Queue'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                if (artist.trim().isNotEmpty)
                  Text(
                    artist.trim(),
                    style: TextStyle(color: KokeColors.of(dialog).muted),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('CANCEL'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('ADD TO QUEUE'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void openSearch({bool submitExisting = false}) {
    if (!searchOpen) setState(() => searchOpen = true);
    restartDiscoveryTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && searchOpen) searchFocus.requestFocus();
    });
    if (submitExisting && query.text.trim().isNotEmpty) {
      unawaited(searchKaraoke(query.text));
    }
  }

  void closeSearch() {
    if (!searchOpen) return;
    // A dismissed search must not repopulate Home from an in-flight response.
    searchGeneration++;
    selectedSuggestionId = null;
    selectedSongbookEntry = null;
    searchFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      searchOpen = false;
      query.clear();
      activeSearchQuery = null;
      searching = false;
      searchError = null;
      results = const [];
    });
    restartDiscoveryTimer();
  }

  Future<void> runCommand(
    Future<SharedCommandResult> Function() send, {
    Future<void> Function()? onAccepted,
    String? queueSongTitle,
  }) async {
    if (commandBusy || !session.canWrite) return;
    final couldAutoplay =
        queueSongTitle != null &&
        session.playback.playbackId == null &&
        session.playback.status == 'idle';
    setState(() => commandBusy = true);
    try {
      final result = await send();
      if (mounted && queueSongTitle != null) {
        if (result.accepted && couldAutoplay) {
          final current = session.playback;
          if (current.playbackId != null) {
            awaitingAutoplayId = current.playbackId;
            onAutoplayChanged();
            if (awaitingAutoplayId != null) {
              notice('Starting on TV', singleLine: true);
            }
          } else {
            notice(
              session.upcoming.isEmpty
                  ? 'Added to queue; awaiting TV status'
                  : 'Added to queue; playback unavailable',
              tone: KokeNoticeTone.warning,
            );
          }
        } else {
          queueNotice(
            queueSongTitle,
            added: result.accepted,
            reason: result.accepted ? null : result.reason,
          );
        }
      }
      if (result.accepted && onAccepted != null) await onAccepted();
      if (mounted && !result.accepted && queueSongTitle == null) {
        notice('TV command failed', tone: KokeNoticeTone.error);
      }
    } catch (_) {
      if (mounted) {
        if (queueSongTitle != null) {
          queueNotice(
            queueSongTitle,
            added: false,
            reason: 'Check the TV connection and try again.',
          );
        } else {
          notice('TV command failed', tone: KokeNoticeTone.error);
        }
      }
    } finally {
      if (mounted) setState(() => commandBusy = false);
    }
  }

  Future<void> scanQr() async {
    final raw = await Navigator.of(context)
        .push<String>(kokePageRoute(context, (_) => const KokeQrScannerPage()));
    if (raw != null && mounted) await join(raw);
  }

  Future<void> pasteQr() async {
    if (!kDebugMode) return;
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualOfferDialog(),
    );
    if (raw != null && mounted) await join(raw);
  }

  Future<void> join(String raw) async {
    try {
      final invitation = SharedInvitation.parse(raw);
      await session.checkInvitationPairing(invitation);
      final pin = await askPin();
      if (pin == null) return;
      await session.joinQr(invitation, pin);
      if (mounted) {
        notice('TV connected successfully', tone: KokeNoticeTone.success);
      }
    } catch (error) {
      if (error is PairingConflictException ||
          error is PairingRecoveryException) {
        if (mounted) notice(error.toString(), tone: KokeNoticeTone.warning);
        return;
      }
      if (error is FormatException) {
        session.reportJoinValidationError(
          expired:
              error.message ==
              'Shared-session QR expired; scan the current TV QR',
          invalidPin:
              error.message == 'Enter the six-digit PIN shown on the TV',
        );
      }
      if (mounted) {
        notice('Unable to connect to TV', tone: KokeNoticeTone.error);
      }
    }
  }

  Future<String?> askPin() async {
    var pin = '';
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Join TV session'),
        content: TextField(
          onChanged: (value) => pin = value,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: 'Six-digit shared PIN shown on TV',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, pin),
            child: const Text('Join'),
          ),
        ],
      ),
    );
  }

  Widget homeSearchBar() => KokePressScale(
    child: Material(
      color: panel,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const Key('home_search_bar'),
        onTap: openSearch,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 56,
          padding: const EdgeInsets.only(
            left: KokeSpace.lg,
            right: KokeSpace.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  query.text.isEmpty
                      ? 'Search song title or artist'
                      : query.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: query.text.isEmpty ? colors.muted : colors.text,
                    ),
                ),
              ),
              IconButton(
                key: const Key('home_search_icon'),
                tooltip: 'Open karaoke search',
                onPressed: () => openSearch(submitExisting: true),
                icon: Icon(Icons.search_rounded, color: colors.cyan),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget searchResultCard(LiveKaraokeResult result) => KokeStateTransition(
    stateKey: result.videoId,
    child: Container(
      margin: const EdgeInsets.only(bottom: KokeSpace.sm),
      padding: const EdgeInsets.fromLTRB(
        KokeSpace.md,
        KokeSpace.md,
        KokeSpace.sm,
        KokeSpace.md,
      ),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.music_note_rounded, color: highlight, size: 24),
          const SizedBox(width: KokeSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  result.channelTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('search-favorite-${result.videoId}'),
            tooltip: isFavorite('video:${result.videoId}')
                ? 'Remove from Favorites'
                : 'Save to Favorites',
            onPressed: () => unawaited(toggleFavorite(searchFavorite(result))),
            icon: AnimatedSwitcher(
              duration: KokeMotion.duration(context, KokeMotion.standard),
              child: Icon(
                isFavorite('video:${result.videoId}')
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                key: ValueKey(isFavorite('video:${result.videoId}')),
                color: colors.cyan,
                size: 20,
              ),
            ),
          ),
          AnimatedBuilder(
            animation: session,
            builder: (context, _) => TextButton(
              onPressed: session.canWrite && !commandBusy
                  ? () async {
                      if (session.nickname == null) {
                        await requestNickname();
                        return;
                      }
                      final songbookEntry = selectedSongbookEntry;
                      final display = songDisplay(
                        result.title,
                        channel: result.channelTitle,
                        searchQuery: result.searchQuery,
                        catalogMatch: songbookEntry == null
                            ? null
                            : confirmedSongbookDisplay(
                                result.title,
                                songTitle: songbookEntry.title,
                                artist: songbookEntry.artist,
                                channel: result.channelTitle,
                              ),
                      );
                      final confirmed = await confirmAddToQueue(
                        display.title,
                        artist: display.artist,
                      );
                      if (!confirmed || !mounted || session.nickname == null) {
                        return;
                      }
                      final suggestionId = selectedSuggestionId;
                      unawaited(
                        runCommand(
                          () => session.addVideo(
                            result.videoId,
                            result.title,
                            result.channelTitle,
                          ),
                          queueSongTitle: display.title,
                          onAccepted: suggestionId == null
                              ? null
                              : () async {
                                  try {
                                    await (await discoveryFuture)
                                        .recordQueueAddition(suggestionId);
                                  } catch (_) {
                                    /* Local ranking must not affect queue. */
                                  }
                                },
                        ),
                      );
                    }
                  : null,
              style: TextButton.styleFrom(
                maximumSize: const Size(112, double.infinity),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              ),
              child: Text(
                'Add to queue',
                maxLines: 2,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget floatingSearchOverlay() => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: KokeMotion.duration(context, KokeMotion.medium),
    curve: KokeMotion.enter,
    builder: (context, amount, child) => Opacity(
      opacity: amount,
      child: Transform.translate(
        offset: Offset(0, KokeMotion.reduced(context) ? 0 : 12 * (1 - amount)),
        child: child,
      ),
    ),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: ColoredBox(
        color: Theme.of(context).brightness == Brightness.dark
            ? colors.background.withValues(alpha: .85)
            : colors.text.withValues(alpha: .6),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.elevated,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: colors.cyan, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 18,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: TextField(
                            key: const Key('floating_search_field'),
                            controller: query,
                            focusNode: searchFocus,
                            onChanged: (_) {
                              selectedSuggestionId = null;
                              selectedSongbookEntry = null;
                            },
                            textInputAction: TextInputAction.search,
                            onSubmitted: searchKaraoke,
                            decoration: InputDecoration(
                              hintText: 'Search song title or artist',
                              filled: false,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 16,
                              ),
                              suffixIcon: IconButton(
                                key: const Key('floating_search_icon'),
                                tooltip: 'Run karaoke search',
                                onPressed: () =>
                                    unawaited(searchKaraoke(query.text)),
                                icon: Icon(
                                  Icons.search_rounded,
                                  color: colors.cyan,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Close search',
                        onPressed: closeSearch,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0x66000000),
                        ),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KokeSpace.lg),
                  KokeStateTransition(
                    stateKey: searching ? 'loading' : searchError ?? 'ready',
                    child: searching
                        ? const SizedBox.shrink()
                        : searchError != null
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    searchError!,
                                    style: TextStyle(
                                      color:
                                          searchError ==
                                                  'No karaoke results available.' ||
                                              searchError == 'Enter a song title or artist.'
                                          ? colors.highlight
                                          : colors.errorText,
                                    ),
                                  ),
                                ),
                                if (searchError !=
                                        'No karaoke results available.' &&
                                    searchError !=
                                        'Enter a song title or artist.')
                                  TextButton(
                                    onPressed: () =>
                                        unawaited(searchKaraoke(query.text)),
                                    child: const Text('Retry'),
                                  ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Expanded(
                    child: searching && results.isEmpty
                        ? ListView(
                            children: const [
                              KokeSkeletonRows(
                                count: 3,
                                kind: KokeSkeletonKind.search,
                              ),
                            ],
                          )
                        : KokeContentFade(
                            child: KokeStateTransition(
                              stateKey: results.map((result) => result.videoId).join(','),
                              child: ListView(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                children: [
                                  for (final result in results)
                                    searchResultCard(result),
                                ],
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget discoverSongs() {
    final category = discoveryCategories[discoveryPage];
    final songs = featuredSongs[category.name] ?? const <SongbookEntry>[];
    final onlineSongs = category.isDynamic
        ? visibleTrendingSongs
        : visibleOnlineSongs;
    final online =
        selectedSource[category.name] == RecommendationSource.online &&
        onlineSongs.isNotEmpty;
    final songbook =
        selectedSource[category.name] == RecommendationSource.songbook &&
        songs.isNotEmpty;
    final loading = !online && !songbook &&
        (category.isDynamic
            ? !trendingLoaded || trendingLoading
            : discoveryLoading && songs.isEmpty);
    const visibleDotLimit = 5;
    final dotCount = discoveryCategories.length < visibleDotLimit
        ? discoveryCategories.length
        : visibleDotLimit;
    var firstDot = discoveryPage - dotCount ~/ 2;
    if (firstDot < 0) firstDot = 0;
    final lastStart = discoveryCategories.length - dotCount;
    if (firstDot > lastStart) firstDot = lastStart;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'DISCOVER SONGS',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(color: highlight),
              ),
            ),
            TextButton.icon(
              key: const Key('my_library_entry'),
              onPressed: () => unawaited(openMyLibrary()),
              icon: Icon(
                Icons.favorite_border_rounded,
                size: 18,
                color: colors.cyan,
              ),
              label: Text('My Library', style: TextStyle(color: colors.cyan)),
            ),
          ],
        ),
        const SizedBox(height: KokeSpace.md),
        GestureDetector(
          key: const Key('discovery_carousel'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            discoveryDragging = true;
            discoveryDragOffset = 0;
            discoveryTimer?.cancel();
            discoveryTimer = null;
          },
          onHorizontalDragUpdate: (details) {
            discoveryDragOffset += details.delta.dx;
          },
          onHorizontalDragEnd: (_) {
            final offset = discoveryDragOffset;
            discoveryDragging = false;
            discoveryDragOffset = 0;
            if (offset.abs() >= 40) {
              session.markUserActivity();
              final direction = offset < 0 ? 1 : -1;
              setState(() {
                discoverySlideDirection = direction;
                discoveryPage =
                    (discoveryPage + direction + discoveryCategories.length) %
                    discoveryCategories.length;
              });
              onDiscoveryPageChanged();
            }
            restartDiscoveryTimer();
          },
          onHorizontalDragCancel: () {
            discoveryDragging = false;
            discoveryDragOffset = 0;
            restartDiscoveryTimer();
          },
          child: AnimatedSize(
            // AnimatedSize cannot safely notify its layout listener with a
            // zero duration during layout; one microsecond is visually instant.
            duration: KokeMotion.reduced(context)
                ? const Duration(microseconds: 1)
                : KokeMotion.carousel,
            alignment: Alignment.topCenter,
            child: ClipRect(
              child: AnimatedSwitcher(
                key: const Key('discovery_sliding_switcher'),
                duration: KokeMotion.duration(context, KokeMotion.carousel),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: current == null ? previous : [...previous, current],
                ),
                transitionBuilder: (child, animation) {
                  final incoming = child.key == ValueKey<int>(discoveryPage);
                  final offset = Offset(
                    (incoming
                            ? discoverySlideDirection
                            : -discoverySlideDirection)
                        .toDouble(),
                    0,
                  );
                  return KokeMotion.reduced(context)
                      ? child
                      : SlideTransition(
                          position: Tween<Offset>(
                            begin: offset,
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        );
                },
                child: KeyedSubtree(
                  key: ValueKey<int>(discoveryPage),
                  child: Container(
                    key: Key('discovery-category-${category.name}'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(KokeSpace.lg),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(color: highlight),
                        ),
                        const SizedBox(height: KokeSpace.xs),
                        Text(
                          category.isDynamic && songbook
                              ? 'Curated Songbook picks, not a current trend chart'
                              : category.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                        const SizedBox(height: KokeSpace.sm),
                        if (loading)
                          const KokeSkeletonRows(count: 5)
                        else
                          KokeContentFade(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  if (online)
                                    for (final song in onlineSongs)
                                      SongbookSongRow(
                                        entry: SongbookEntry(
                                          id: song.videoId,
                                          originalNumber: '',
                                          title: song.title,
                                          artist: song.artist,
                                          category: category.name,
                                          sourcePage: 0,
                                        ),
                                        badgeIcon: Icons.music_note_rounded,
                                        onSearch: () => chooseTrendingSong(song),
                                        isFavorite: isFavorite('video:${song.videoId}'),
                                        onFavorite: () => unawaited(
                                          toggleOnlineFavorite(song, category),
                                        ),
                                      )
                                  else if (songbook)
                                    for (final song in songs)
                                      SongbookSongRow(
                                        entry: song,
                                        badgeIcon: Icons.music_note_rounded,
                                        onSearch: () =>
                                            unawaited(chooseSuggestedSong(song)),
                                        isFavorite: isFavorite('songbook:${song.id}'),
                                        onFavorite: () => unawaited(
                                          toggleFavorite(songbookFavorite(song)),
                                        ),
                                      )
                                  else if (category.isDynamic)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: KokeSpace.md,
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            trendingUnavailable
                                                ? 'Trending music is unavailable right now.'
                                                : 'No identifiable chart songs available yet.',
                                            style: TextStyle(color: colors.muted),
                                          ),
                                          if (trendingUnavailable)
                                            TextButton(
                                              onPressed: () =>
                                                  unawaited(loadTrendingSongs()),
                                              child: const Text('Retry'),
                                            ),
                                        ],
                                      ),
                                    )
                                  else if (discoveryError != null)
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(discoveryError!),
                                        TextButton(
                                          onPressed: () => unawaited(loadDiscovery()),
                                          child: const Text('Retry'),
                                        ),
                                      ],
                                    )
                                  else if (songs.isEmpty)
                                    Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: KokeSpace.md,
                                      ),
                                      child: Text(
                                        'No reviewed picks in this category yet.',
                                        style: TextStyle(color: colors.muted),
                                      ),
                                    )
                                  else
                                    for (final song in songs)
                                      SongbookSongRow(
                                        entry: song,
                                        badgeIcon: Icons.music_note_rounded,
                                        onSearch: () =>
                                            unawaited(chooseSuggestedSong(song)),
                                        isFavorite: isFavorite('songbook:${song.id}'),
                                        onFavorite: () => unawaited(
                                          toggleFavorite(songbookFavorite(song)),
                                        ),
                                      ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: KokeSpace.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var index = firstDot; index < firstDot + dotCount; index++)
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: Key('discovery-dot-$index'),
                  borderRadius: BorderRadius.circular(5),
                  onTap: () {
                    if (index != discoveryPage) {
                      setState(() {
                        discoverySlideDirection = index > discoveryPage ? 1 : -1;
                        discoveryPage = index;
                      });
                      onDiscoveryPageChanged();
                    }
                    restartDiscoveryTimer();
                  },
                  child: SizedBox(
                    width: index == discoveryPage ? 24 : 13,
                    height: 20,
                    child: Center(
                      child: AnimatedContainer(
                        duration: KokeMotion.duration(
                          context,
                          KokeButtonFeedback.transition,
                        ),
                        width: index == discoveryPage ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: index == discoveryPage
                              ? colors.active
                              : colors.surfaceAlt,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget homeAction(
    IconData icon,
    String label,
    String subtitle,
    VoidCallback onTap,
  ) => KokePressScale(
    builder: (context, pressed) => Material(
      color: pressed ? colors.pressedSurface : panel,
      animationDuration: KokeMotion.duration(
        context,
        KokeButtonFeedback.transition,
      ),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        key: Key('home-action-${label.toLowerCase()}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: AnimatedContainer(
          duration: KokeMotion.duration(context, KokeButtonFeedback.transition),
          curve: KokeMotion.enter,
          height: (MediaQuery.textScalerOf(context).scale(64) + 24)
              .clamp(88.0, double.infinity)
              .toDouble(),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: pressed ? colors.cyan : colors.border),
          ),
          child: Row(
            children: [
              Container(
                key: Key('home-action-icon-tile-${label.toLowerCase()}'),
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.navigationTile,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 23,
                  color: pressed ? colors.cyan : colors.navigationIcon,
                ),
              ),
              const SizedBox(width: KokeSpace.sm),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: colors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !searchOpen,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && searchOpen) closeSearch();
    },
    child: Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    KokeSpace.xl,
                    KokeSpace.xxl,
                    KokeSpace.xl,
                    KokeSpace.xxl,
                  ),
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 42,
                          height: 42,
                          child: ClipRect(
                            child: OverflowBox(
                              maxWidth: 84,
                              maxHeight: 84,
                              child: Image.asset(
                                'assets/branding/K-OKE-header.png',
                                key: const Key('official_logo'),
                                width: 84,
                                height: 84,
                                fit: BoxFit.contain,
                                semanticLabel: 'K-OKE logo',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'K-OKE',
                                maxLines: 1,
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  color: KokeColors.of(context).text,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.onToggleTheme != null)
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: IconButton(
                              key: const Key('theme_toggle'),
                              tooltip:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? 'Switch to light mode'
                                  : 'Switch to dark mode',
                              onPressed: widget.onToggleTheme,
                              style: IconButton.styleFrom(
                                backgroundColor: KokeColors.of(context)
                                    .surfaceAlt,
                              ),
                              icon: AnimatedSwitcher(
                                duration: KokeMotion.duration(
                                  context,
                                  KokeMotion.standard,
                                ),
                                child: Icon(
                                  Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Icons.wb_sunny_rounded
                                      : Icons.dark_mode_rounded,
                                  key: ValueKey(Theme.of(context).brightness),
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? KokeColors.of(context).highlight
                                      : KokeColors.of(context).cyan,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: KokeSpace.lg),
                    homeSearchBar(),
                    const SizedBox(height: KokeSpace.xl),
                    Row(
                      children: [
                        Expanded(
                          child: homeAction(
                            Icons.auto_stories_rounded,
                            'Songbook',
                            'Browse songs',
                            () => unawaited(openSongbook()),
                          ),
                        ),
                        const SizedBox(width: KokeSpace.md),
                        Expanded(
                          child: homeAction(
                            Icons.settings_remote_rounded,
                            'Remote',
                            'Control playback',
                            openRemote,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: KokeSpace.md),
                    Row(
                      children: [
                        Expanded(
                          child: homeAction(
                            Icons.queue_music_rounded,
                            'Queue',
                            'Upcoming songs',
                            openQueue,
                          ),
                        ),
                        const SizedBox(width: KokeSpace.md),
                        Expanded(
                          child: homeAction(
                            Icons.cast_connected_rounded,
                            'Connection',
                            'Join or manage TV',
                            openConnection,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: KokeSpace.xxl),
                    discoverSongs(),
                    const SizedBox(height: KokeSpace.lg),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) =>
                            PrivacyLegalPage(consentRequired: false,
                                onDeleteLocal: clearLocalLibraryForLegal)),
                      ),
                      child: const Text('Privacy & Legal'),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: KokeMotion.duration(context, KokeMotion.standard),
                child: searchOpen
                    ? KeyedSubtree(
                        key: const ValueKey('search-open'),
                        child: floatingSearchOverlay(),
                      )
                    : const SizedBox.shrink(key: ValueKey('search-closed')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ManualOfferDialog extends StatefulWidget {
  const _ManualOfferDialog();

  @override
  State<_ManualOfferDialog> createState() => _ManualOfferDialogState();
}

class _ManualOfferDialogState extends State<_ManualOfferDialog> {
  final controller = TextEditingController();
  String? validationError;

  void submit() {
    try {
      SharedInvitation.parse(controller.text);
      Navigator.pop(context, controller.text);
    } on FormatException {
      setState(() {
        validationError =
            'Invalid or expired invitation. Paste the current TV QR JSON.';
      });
    } catch (_) {
      setState(() {
        validationError =
            'Invalid invitation JSON. Check the text and try again.';
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Paste Invitation JSON'),
    content: TextField(
      controller: controller,
      minLines: 2,
      maxLines: 5,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.none,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      onChanged: (_) {
        if (validationError != null) setState(() => validationError = null);
      },
      decoration: InputDecoration(
        hintText: 'Paste the TV QR JSON',
        errorText: validationError,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: submit, child: const Text('Connect')),
    ],
  );
}
