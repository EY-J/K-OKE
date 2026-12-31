import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../koke_ui_tokens.dart';
import '../koke_motion.dart';
import '../koke_theme.dart';
import '../koke_skeleton.dart';
import '../koke_content_state.dart';
import 'songbook_repository.dart';
import 'songbook_song_row.dart';

/// Offline source-index browser. A selection starts the existing karaoke
/// discovery flow; no PDF row is directly queued or treated as a video.
class SongbookSection extends StatefulWidget {
  const SongbookSection({
    super.key,
    required this.onSelect,
    this.onClose,
    this.openRepository,
    this.initialCategory = 'All',
    this.lazyRows = false,
  });

  final void Function(SongbookEntry) onSelect;
  final VoidCallback? onClose;
  final Future<SongbookReader> Function()? openRepository;
  final String initialCategory;
  final bool lazyRows;

  @override
  State<SongbookSection> createState() => _SongbookSectionState();
}

class _SongbookSectionState extends State<SongbookSection> {
  KokeColors get colors => KokeColors.of(context);
  Color get card => colors.surfaceAlt;
  Color get muted => colors.muted;

  final text = TextEditingController();
  final _resultsScroll = ScrollController();
  SongbookReader? repository;
  List<SongbookEntry> entries = const [];
  late String category;
  String letter = '';
  String? error;
  int page = 0;
  int generation = 0;
  bool loading = true;
  bool _letterSheetOpen = false;

  @override
  void initState() {
    super.initState();
    category = songbookCategories.contains(widget.initialCategory)
        ? widget.initialCategory
        : 'All';
    unawaited(_open());
  }

  Future<void> _open() async {
    if (mounted && !loading) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final opened = await (widget.openRepository ?? SongbookRepository.open)();
      if (!mounted) {
        await opened.close();
        return;
      }
      repository = opened;
      await _load();
    } catch (failure, stack) {
      songbookDebugFailure('section-open', failure, stack);
      if (mounted) {
        setState(() {
          error = 'Offline songbook could not be opened.';
          loading = false;
        });
      }
    }
  }

  Future<void> _load() async {
    final repo = repository;
    if (repo == null) return;
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      songbookDebug('browse category=$category page=${page + 1} '
          'letter-filter=${letter.isNotEmpty} query-filter=${text.text.isNotEmpty}');
      final found = await repo.browse(
        category: category,
        letter: letter,
        query: text.text,
        page: page,
      );
      songbookDebug('browse-ready page=${page + 1} rows=${found.length}');
      if (mounted && request == generation) {
        setState(() {
          entries = found;
          loading = false;
        });
      }
    } catch (failure, stack) {
      songbookDebugFailure('browse', failure, stack);
      if (mounted && request == generation) {
        setState(() {
          error = 'Could not read this songbook page.';
          loading = false;
        });
      }
    }
  }

  void _filter({String? newCategory, String? newLetter, int? newPage}) {
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    setState(() {
      category = newCategory ?? category;
      letter = newLetter ?? letter;
      page = newPage ?? 0;
    });
    unawaited(_load());
  }

  Future<void> _chooseLetter() async {
    if (_letterSheetOpen) return;
    FocusScope.of(context).unfocus();
    setState(() => _letterSheetOpen = true);
    String? choice;
    try {
      choice = await showKokeBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: colors.elevated,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (sheetContext) {
          final sheetColors = KokeColors.of(sheetContext);
          final sheetText = Theme.of(sheetContext).textTheme;
          final columns = MediaQuery.sizeOf(sheetContext).width < 360 ? 5 : 6;

          Widget option(String value, String label, {bool all = false}) {
            final chosen = letter == value;
            final radius = BorderRadius.circular(11);
            return KokePressScale(
              child: AnimatedContainer(
                key: Key('songbook-letter-${all ? 'all' : value}'),
                duration: KokeMotion.duration(
                  sheetContext,
                  KokeMotion.standard,
                ),
                decoration: BoxDecoration(
                  color: chosen
                      ? sheetColors.cyan.withValues(alpha: .14)
                      : sheetColors.surfaceAlt,
                  borderRadius: radius,
                  border: chosen
                      ? Border.all(
                          color: sheetColors.cyan.withValues(alpha: .55),
                        )
                      : null,
                ),
                child: Semantics(
                  selected: chosen,
                  button: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: radius,
                      onTap: () => Navigator.of(sheetContext).pop(value),
                      child: Center(
                        child: all
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      label,
                                      style: sheetText.labelLarge?.copyWith(
                                        color: chosen
                                            ? sheetColors.cyan
                                            : sheetColors.text,
                                      ),
                                    ),
                                    if (chosen)
                                      FaIcon(
                                        FontAwesomeIcons.check,
                                        color: sheetColors.cyan,
                                        size: 20,
                                      ),
                                  ],
                                ),
                              )
                            : Text(
                                label,
                                style: sheetText.labelLarge?.copyWith(
                                  color: chosen
                                      ? sheetColors.cyan
                                      : sheetColors.text,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * .86,
              ),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: sheetColors.muted.withValues(alpha: .55),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Choose a letter',
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Filter songs alphabetically',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: sheetColors.muted),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 48,
                        child: option('', 'All letters', all: true),
                      ),
                      const SizedBox(height: 12),
                      GridView.builder(
                        key: const Key('songbook-alphabet-grid'),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: 26,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 7,
                          crossAxisSpacing: 7,
                          mainAxisExtent: KokeButtons.target,
                        ),
                        itemBuilder: (context, index) {
                          final value = String.fromCharCode(65 + index);
                          return option(value, value);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _letterSheetOpen = false);
    }
    if (mounted && choice != null && choice != letter) {
      _filter(newLetter: choice);
    }
  }

  @override
  void dispose() {
    generation++;
    text.dispose();
    _resultsScroll.dispose();
    if (repository case final opened?) unawaited(opened.close());
    super.dispose();
  }

  Widget _categoryTab(String value) {
    final active = category == value;
    return Expanded(
      child: AnimatedContainer(
        duration: KokeMotion.duration(context, KokeMotion.fast),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              width: 2,
              color: active ? colors.cyan : Colors.transparent,
            ),
          ),
        ),
        child: Semantics(
          selected: active,
          button: true,
          child: InkWell(
            key: Key('songbook-category-${value.toLowerCase()}'),
            onTap: () => _filter(newCategory: value),
            overlayColor: KokeButtonFeedback.overlay(colors.cyan),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: KokeButtons.target),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: KokeSpace.sm),
                child: Center(
                  child: Text(
                    value,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? colors.cyan : muted,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Songbook', style: type.headlineMedium)),
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Close songbook',
                onPressed: widget.onClose,
                icon: FaIcon(FontAwesomeIcons.xmark, size: 20, color: muted),
              ),
          ],
        ),
        const SizedBox(height: KokeSpace.md),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final value in ['All', 'OPM', 'International'])
                _categoryTab(value),
            ],
          ),
        ),
        const SizedBox(height: KokeSpace.lg),
        TextField(
          controller: text,
          onChanged: (_) => _filter(),
          cursorColor: colors.cyan,
          textAlignVertical: TextAlignVertical.center,
          style: type.bodyMedium,
          decoration: InputDecoration(
            hintText: 'Search title, artist or number',
            hintMaxLines: 3,
            hintStyle: type.bodyMedium?.copyWith(color: muted),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: KokeSpace.md,
              vertical: KokeSpace.sm,
            ),
            prefixIcon: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: FaIcon(
                FontAwesomeIcons.magnifyingGlass,
                size: 20,
                color: colors.cyan,
              ),
            ),
            suffixIcon: text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear songbook search',
                    onPressed: () {
                      text.clear();
                      _filter();
                    },
                    icon: FaIcon(
                      FontAwesomeIcons.xmark,
                      size: 18,
                      color: muted,
                    ),
                  ),
            filled: true,
            fillColor: card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(KokeSpace.md),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: KokeSpace.md),
        Row(
          children: [
            Expanded(child: Text('Songs', style: type.titleLarge)),
            const SizedBox(width: KokeSpace.sm),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Tooltip(
                  message: 'Filter by first letter',
                  child: TextButton.icon(
                    key: const Key('songbook-letter-filter'),
                    onPressed: _chooseLetter,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.cyan,
                      minimumSize: const Size.square(KokeButtons.target),
                      padding: const EdgeInsets.symmetric(
                        horizontal: KokeSpace.sm,
                      ),
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: AnimatedRotation(
                      turns: _letterSheetOpen ? .5 : 0,
                      duration: KokeMotion.duration(context, KokeMotion.fast),
                      child: const FaIcon(
                        FontAwesomeIcons.chevronDown,
                        size: 12,
                      ),
                    ),
                    label: Text(letter.isEmpty ? 'All letters' : letter),
                  ),
                ),
              ),
            ),
          ],
        ),
        Divider(height: 1, color: colors.border),
        const SizedBox(height: KokeSpace.xs),
      ],
    );
  }

  Widget _resultsStatus() {
    if (loading && entries.isEmpty) {
      return const KokeSkeletonRows(count: 5, kind: KokeSkeletonKind.songbook);
    }
    if (loading) {
      return Text(
        'Updating Songbook…',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    if (error != null) {
      return KokeContentState(
        icon: FontAwesomeIcons.bookOpen,
        title: 'Songbook unavailable',
        description: entries.isEmpty
            ? 'K-OKE couldn’t open these songs. Try again.'
            : 'These are the previous results. Try loading this page again.',
        error: true,
        onRetry: () {
          songbookDebug('retry step=${repository == null ? 'open' : 'browse'}');
          unawaited(repository == null ? _open() : _load());
        },
      );
    }
    if (entries.isEmpty) {
      return const KokeContentState(
        icon: FontAwesomeIcons.magnifyingGlassMinus,
        title: 'No songs match this search.',
        description: 'Try a different title, artist, or song number.',
      );
    }
    return const SizedBox.shrink();
  }

  Widget _songRow(SongbookEntry entry) => SongbookSongRow(
    key: ValueKey(entry.id),
    entry: entry,
    plain: true,
    onSearch: () => widget.onSelect(entry),
  );

  Widget _eagerRows() =>
      Column(children: [for (final entry in entries) _songRow(entry)]);

  Widget _footer() => Column(
    children: [
      const SizedBox(height: KokeSpace.sm),
      Row(
        children: [
          Expanded(
            child: Text(
              'Page ${page + 1} · ${entries.length} songs',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: muted),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: page > 0 && !loading
                ? () => _filter(newPage: page - 1)
                : null,
            icon: const FaIcon(FontAwesomeIcons.chevronLeft),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: entries.length == songbookPageSize && !loading
                ? () => _filter(newPage: page + 1)
                : null,
            icon: const FaIcon(FontAwesomeIcons.chevronRight),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      KokeSpace.xl,
      KokeSpace.lg,
      KokeSpace.xl,
      KokeSpace.lg,
    ),
    child: widget.lazyRows
        ? LayoutBuilder(
            builder: (context, constraints) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // On short viewports, the controls can scroll while results
                // retain a separate scroll area.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * .65,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    child: _header(),
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    controller: _resultsScroll,
                    slivers: [
                      SliverToBoxAdapter(child: _resultsStatus()),
                      SliverList.builder(
                        itemCount: entries.length,
                        itemBuilder: (context, index) =>
                            _songRow(entries[index]),
                      ),
                      SliverToBoxAdapter(child: _footer()),
                    ],
                  ),
                ),
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_header(), _resultsStatus(), _eagerRows(), _footer()],
          ),
  );
}
