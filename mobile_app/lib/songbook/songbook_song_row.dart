import 'package:material_ui/material_ui.dart';

import '../koke_ui_tokens.dart';
import '../koke_motion.dart';
import '../koke_theme.dart';
import 'songbook_repository.dart';

/// The shared source-index row used by Songbook and Discover Songs.
class SongbookSongRow extends StatelessWidget {
  const SongbookSongRow({
    super.key,
    required this.entry,
    required this.onSearch,
    this.badgeLabel,
    this.badgeIcon,
    this.supportingText,
    this.onFavorite,
    this.isFavorite = false,
  });

  final SongbookEntry entry;
  final VoidCallback onSearch;
  final String? badgeLabel;
  final IconData? badgeIcon;
  final String? supportingText;
  final VoidCallback? onFavorite;
  final bool isFavorite;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final extraNumbers = entry.sourceNumbers
        .where((number) => number != entry.originalNumber)
        .toList();
    return Column(
      children: [
        KokePressScale(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: KokeSpace.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      key: Key('songbook-number-${entry.id}'),
                      width: badgeIcon == null ? 56 : 38,
                      padding: const EdgeInsets.symmetric(
                        horizontal: KokeSpace.xs,
                        vertical: KokeSpace.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colors.badge,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: badgeIcon == null
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                badgeLabel ?? entry.originalNumber,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: colors.songNumber,
                                ),
                              ),
                            )
                          : Icon(badgeIcon, size: 20, color: colors.songNumber),
                    ),
                    const SizedBox(width: KokeSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: KokeSpace.xs),
                          Text(
                            entry.artist.isEmpty
                                ? 'Artist not listed'
                                : entry.artist,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                          if (extraNumbers.isNotEmpty && badgeIcon == null)
                            Text(
                              'Also #${extraNumbers.join(', #')}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          if (supportingText != null)
                            Text(
                              supportingText!,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onFavorite != null) IconButton(
                      key: Key('discover-favorite-${entry.id}'),
                      tooltip: isFavorite ? 'Remove from Favorites' : 'Save to Favorites',
                      onPressed: onFavorite,
                      icon: AnimatedSwitcher(
                        duration: KokeMotion.duration(context, KokeMotion.standard),
                        child: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          key: ValueKey(isFavorite), color: colors.cyan, size: 20),
                      ),
                    ),
                    const SizedBox(width: KokeSpace.sm),
                    Material(
                      key: Key('songbook-search-surface-${entry.id}'),
                      color: colors.surfaceAlt,
                      elevation: 2,
                      shadowColor: const Color(0x66000000),
                      shape: const CircleBorder(),
                      child: IconButton(
                        key: Key('songbook-search-${entry.id}'),
                        tooltip: 'Search karaoke for ${entry.title}',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: onSearch,
                        icon: Icon(
                          Icons.search_rounded,
                          color: colors.cyan,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.7,
          indent: badgeIcon == null ? 68 : 50,
          color: colors.border,
        ),
      ],
    );
  }
}
