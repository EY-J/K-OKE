import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../koke_ui_tokens.dart';
import '../koke_motion.dart';
import '../koke_theme.dart';
import '../song_row.dart';
import 'songbook_repository.dart';

/// The shared source-index row used by Songbook and Discover Songs.
class SongbookSongRow extends StatelessWidget {
  const SongbookSongRow({
    super.key,
    required this.entry,
    required this.onSearch,
    this.badgeLabel,
    this.showNumber = true,
    this.supportingText,
    this.plain = false,
  });

  final SongbookEntry entry;
  final VoidCallback onSearch;
  final String? badgeLabel;
  final bool showNumber;
  final String? supportingText;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final artist = entry.artist.isEmpty ? 'Artist not listed' : entry.artist;
    final extraNumbers = entry.sourceNumbers
        .where((number) => number != entry.originalNumber)
        .toList();
    final searchButton = IconButton(
      key: Key('songbook-search-${entry.id}'),
      tooltip: 'Search karaoke for ${entry.title}',
      constraints: const BoxConstraints.tightFor(
        width: KokeButtons.target,
        height: KokeButtons.target,
      ),
      padding: EdgeInsets.zero,
      onPressed: onSearch,
      icon: FaIcon(
        FontAwesomeIcons.magnifyingGlass,
        color: colors.cyan,
        size: 21,
      ),
    );
    final leading = showNumber
        ? Container(
            key: Key('songbook-number-${entry.id}'),
            width: 56,
            padding: plain
                ? const EdgeInsetsDirectional.only(start: KokeSpace.md)
                : const EdgeInsets.symmetric(
                    horizontal: KokeSpace.xs,
                    vertical: KokeSpace.sm,
                  ),
            decoration: plain
                ? null
                : BoxDecoration(
                    color: colors.badge,
                    borderRadius: BorderRadius.circular(10),
                  ),
            child: FittedBox(
              alignment: plain
                  ? AlignmentDirectional.centerStart
                  : Alignment.center,
              fit: BoxFit.scaleDown,
              child: Text(
                badgeLabel ?? entry.originalNumber,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: type.labelSmall?.copyWith(color: colors.songNumber),
              ),
            ),
          )
        : FaIcon(FontAwesomeIcons.music, color: colors.cyan, size: 20);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plain)
          Text(
            entry.title,
            style: type.titleMedium?.copyWith(color: colors.text),
          )
        else
          SongRowText.title(entry.title),
        const SizedBox(height: KokeSpace.xs),
        if (plain)
          Text(artist, style: type.bodyMedium?.copyWith(color: colors.muted))
        else
          SongRowText.metadata(artist),
        if (extraNumbers.isNotEmpty && showNumber)
          SongRowText.metadata('Also #${extraNumbers.join(', #')}'),
        if (supportingText case final text?) SongRowText.metadata(text),
      ],
    );
    return Column(
      children: [
        KokePressScale(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: plain ? KokeSpace.md : KokeSpace.sm,
                ),
                child: plain
                    ? SongCardLayout(
                        minInlineWidth: SongCardLayout.songbookInlineWidth,
                        leading: leading,
                        details: details,
                        actions: searchButton,
                      )
                    : Row(
                        children: [
                          leading,
                          SizedBox(
                            width: showNumber ? KokeSpace.sm : KokeSpace.md,
                          ),
                          Expanded(child: details),
                          const SizedBox(width: KokeSpace.sm),
                          searchButton,
                        ],
                      ),
              ),
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.7,
          indent: !plain && showNumber ? 64 : 0,
          color: colors.border,
        ),
      ],
    );
  }
}
