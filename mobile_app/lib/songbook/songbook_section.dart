import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../koke_ui_tokens.dart';
import '../koke_motion.dart';
import '../koke_theme.dart';
import '../koke_skeleton.dart';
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
  Color get navy => colors.surface;
  Color get card => colors.surfaceAlt;
  Color get muted => colors.muted;

  final text = TextEditingController();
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
    if (mounted && !loading) setState(() { loading = true; error = null; });
    try {
      final opened = await (widget.openRepository ?? SongbookRepository.open)();
      if (!mounted) {
        await opened.close();
        return;
      }
      repository = opened;
      await _load();
    } catch (_) {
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
      final found = await repo.browse(
        category: category,
        letter: letter,
        query: text.text,
        page: page,
      );
      if (mounted && request == generation) {
        setState(() {
          entries = found;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && request == generation) {
        setState(() {
          error = 'Could not read this songbook page.';
          loading = false;
        });
      }
    }
  }

  void _filter({String? newCategory, String? newLetter, int? newPage}) {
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
      choice = await showModalBottomSheet<String>(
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
                                    Icon(
                                      Icons.check_rounded,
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
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: sheetColors.muted,
                        ),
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
                          mainAxisExtent: 46,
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
    if (repository case final opened?) unawaited(opened.close());
    super.dispose();
  }

  Widget _categoryButton(String value) {
    final active = category == value;
    final fill = active ? colors.primaryAction : card;
    final border = active ? colors.primaryAction : colors.border;
    return Expanded(
      child: KokePressScale(
        child: AnimatedContainer(
          duration: KokeMotion.duration(context, KokeMotion.standard),
          curve: KokeMotion.enter,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: InkWell(
            key: Key('songbook-category-${value.toLowerCase()}'),
            borderRadius: BorderRadius.circular(9),
            onTap: () => _filter(newCategory: value),
            child: SizedBox(
              height: 48,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: KokeSpace.xs),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: active ? colors.onAccent : muted,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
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

  Widget _header() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text('SONGBOOK', style: Theme.of(context).textTheme.headlineMedium),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: 'Close songbook',
              onPressed: widget.onClose,
              icon: Icon(Icons.close_rounded, color: muted),
            ),
        ],
      ),
      const SizedBox(height: KokeSpace.lg),
      Row(
        children: [
          _categoryButton('All'),
          const SizedBox(width: KokeSpace.sm),
          _categoryButton('OPM'),
          const SizedBox(width: KokeSpace.sm),
          _categoryButton('International'),
        ],
      ),
      const SizedBox(height: KokeSpace.md),
      TextField(
        controller: text,
        onChanged: (_) => _filter(),
        style: TextStyle(color: colors.text),
        decoration: InputDecoration(
          hintText: 'Search title, artist or number',
          hintStyle: TextStyle(color: muted),
          prefixIcon: Icon(Icons.search_rounded, color: muted),
          suffixIcon: AnimatedSwitcher(
            duration: KokeMotion.duration(context, KokeMotion.fast),
            child: text.text.isEmpty
                ? const SizedBox.shrink(key: ValueKey('no-clear'))
                : IconButton(
                    key: const ValueKey('clear-search'),
                    tooltip: 'Clear songbook search',
                    onPressed: () {
                      text.clear();
                      _filter();
                    },
                    icon: Icon(Icons.close_rounded, color: muted),
                  ),
          ),
          filled: true,
          fillColor: card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      const SizedBox(height: KokeSpace.md),
      KokePressScale(
        child: Material(
          color: card,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            key: const Key('songbook-letter-filter'),
            borderRadius: BorderRadius.circular(9),
            onTap: _chooseLetter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                KokeSpace.md,
                KokeSpace.md,
                KokeSpace.md,
                KokeSpace.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FILTER BY FIRST LETTER',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(color: muted),
                  ),
                  SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            letter.isEmpty ? 'All letters' : letter,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: colors.text,
                            ),
                          ),
                        ),
                        AnimatedContainer(
                          key: const Key('songbook-letter-chevron-tile'),
                          duration: KokeMotion.duration(
                            context,
                            KokeMotion.fast,
                          ),
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: colors.letterFilterTile,
                            border: Border.all(
                              color: colors.letterFilterBorder,
                            ),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: AnimatedRotation(
                            key: const Key('songbook-letter-chevron-rotation'),
                            turns: _letterSheetOpen ? .5 : 0,
                            duration: KokeMotion.duration(
                              context,
                              KokeMotion.standard,
                            ),
                            curve: KokeMotion.enter,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: colors.letterFilterIcon,
                            ),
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
      const SizedBox(height: KokeSpace.xl),
      Divider(color: colors.border, height: 1),
      const SizedBox(height: KokeSpace.lg),
      Text('SONG RESULTS', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: KokeSpace.md),
      KokeStateTransition(
        stateKey: loading
            ? 'loading'
            : error ?? (entries.isEmpty ? 'empty' : 'results'),
        child: loading
            ? entries.isEmpty
                ? const KokeSkeletonRows(count: 5)
                : const SizedBox.shrink()
            : error != null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(error!, style: TextStyle(color: colors.errorText)),
                TextButton(onPressed: () => unawaited(repository == null ? _open() : _load()),
                  child: const Text('Retry')),
              ])
            : entries.isEmpty
            ? Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No songs match this search.',
                  style: TextStyle(color: muted),
                ),
              )
            : const SizedBox.shrink(),
      ),
    ],
  );

  Widget _eagerRows() => AnimatedOpacity(
    duration: KokeMotion.duration(context, KokeMotion.standard),
    opacity: loading ? .55 : 1,
    child: Column(
      children: [
        for (final entry in entries)
          SongbookSongRow(
            key: ValueKey(entry.id),
            entry: entry,
            onSearch: () => widget.onSelect(entry),
          ),
      ],
    ),
  );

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
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: muted),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: page > 0 && !loading
                ? () => _filter(newPage: page - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: entries.length == songbookPageSize && !loading
                ? () => _filter(newPage: page + 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(
      KokeSpace.lg,
      KokeSpace.md,
      KokeSpace.lg,
      KokeSpace.lg,
    ),
    decoration: BoxDecoration(
      color: navy,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: colors.border),
    ),
    child: widget.lazyRows
        ? CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header()),
              SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return AnimatedOpacity(
                    duration: KokeMotion.duration(context, KokeMotion.standard),
                    opacity: loading ? .55 : 1,
                    child: SongbookSongRow(
                      key: ValueKey(entry.id),
                      entry: entry,
                      onSearch: () => widget.onSelect(entry),
                    ),
                  );
                },
              ),
              SliverToBoxAdapter(child: _footer()),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_header(), _eagerRows(), _footer()],
          ),
  );
}
