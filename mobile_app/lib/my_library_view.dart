import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

bool matchesLibrarySong(
  String normalizedQuery, {
  required String title,
  required String artist,
  required String channel,
}) =>
    normalizedQuery.isEmpty ||
    title.toLowerCase().contains(normalizedQuery) ||
    artist.toLowerCase().contains(normalizedQuery) ||
    channel.toLowerCase().contains(normalizedQuery);

String formatLibraryPlayedAt(
  BuildContext context,
  int playedAtMs, {
  required DateTime now,
}) {
  final played = DateTime.fromMillisecondsSinceEpoch(playedAtMs);
  final today = now.toLocal();
  // Compare calendar dates independently of daylight-saving changes.
  final daysAgo = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(played.year, played.month, played.day)).inDays;
  final localizations = MaterialLocalizations.of(context);
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  final date = switch (daysAgo) {
    0 => 'Today',
    1 => 'Yesterday',
    >= 2 && <= 6 => weekdays[played.weekday - 1],
    _ when played.year == today.year => localizations.formatShortMonthDay(
      played,
    ),
    _ => localizations.formatShortDate(played),
  };
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(played),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date, $time';
}

class MyLibraryView extends StatefulWidget {
  const MyLibraryView({
    super.key,
    required this.favoritesBuilder,
    required this.historyBuilder,
    required this.onFilterChanged,
  });

  final Widget Function(String query) favoritesBuilder;
  final Widget Function(String query, DateTime now) historyBuilder;
  final VoidCallback onFilterChanged;

  @override
  State<MyLibraryView> createState() => _MyLibraryViewState();
}

class _MyLibraryViewState extends State<MyLibraryView> {
  final _search = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  DateTime _now = DateTime.now();
  Timer? _midnight;
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshDate);
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final tomorrow = DateTime(_now.year, _now.month, _now.day + 1);
    _midnight = Timer(tomorrow.difference(_now), _refreshDate);
  }

  void _refreshDate() {
    setState(() => _now = DateTime.now());
    _scheduleMidnight();
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    _search.clear();
    setState(() => _searchOpen = false);
    widget.onFilterChanged();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _midnight?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final largeText = KokeHomeCard.prefersSingleColumn(scaler);
    final tabStyle = type.labelMedium!;
    final tabHeight = largeText
        ? scaler.scale(tabStyle.fontSize!) * tabStyle.height! * 2 + KokeSpace.sm
        : null;
    final query = _search.text.trim().toLowerCase();

    return PopScope(
      canPop: !_searchOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searchOpen) _closeSearch();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.background,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          toolbarHeight: KokeType.toolbarHeight(context),
          leadingWidth: KokeButtons.target + KokeSpace.sm,
          leading: Padding(
            padding: const EdgeInsetsDirectional.only(start: KokeSpace.sm),
            child: IconButton(
              tooltip: _searchOpen ? 'Close library search' : 'Back',
              icon: const FaIcon(FontAwesomeIcons.arrowLeft, size: 22),
              onPressed: _searchOpen
                  ? _closeSearch
                  : () => Navigator.pop(context),
            ),
          ),
          title: _searchOpen
              ? TextField(
                  key: const Key('library_search_field'),
                  controller: _search,
                  autofocus: true,
                  cursorColor: colors.cyan,
                  style: type.bodyLarge,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    widget.onFilterChanged();
                    setState(() {});
                  },
                  decoration: const InputDecoration(
                    hintText: 'Search my library',
                    filled: false,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                )
              : const Text('My Library'),
          actions: [
            if (!_searchOpen)
              IconButton(
                tooltip: 'Search my library',
                icon: FaIcon(
                  FontAwesomeIcons.magnifyingGlass,
                  size: 22,
                  color: colors.cyan,
                ),
                onPressed: () => setState(() => _searchOpen = true),
              )
            else if (_search.text.isNotEmpty)
              IconButton(
                tooltip: 'Clear library search',
                icon: FaIcon(
                  FontAwesomeIcons.xmark,
                  size: 18,
                  color: colors.muted,
                ),
                onPressed: () {
                  _search.clear();
                  widget.onFilterChanged();
                  setState(() {});
                },
              ),
            const SizedBox(width: KokeSpace.sm),
          ],
        ),
        body: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              TabBar(
                labelStyle: tabStyle.copyWith(fontWeight: FontWeight.w600),
                labelColor: colors.cyan,
                unselectedLabelColor: colors.muted,
                indicatorColor: colors.cyan,
                labelPadding: largeText
                    ? const EdgeInsets.symmetric(horizontal: KokeSpace.xs)
                    : null,
                tabs: [
                  Tab(height: tabHeight, child: const Text('Favorites')),
                  Tab(
                    height: tabHeight,
                    child: const Text(
                      'Recently Played',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KokeSpace.md),
              Expanded(
                child: TabBarView(
                  children: [
                    widget.favoritesBuilder(query),
                    widget.historyBuilder(query, _now),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LibraryNoMatches extends StatelessWidget {
  const LibraryNoMatches({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(KokeSpace.xxl),
      child: Text('No matching songs', textAlign: TextAlign.center),
    ),
  );
}
