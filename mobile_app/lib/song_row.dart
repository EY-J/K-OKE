import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

/// Text roles shared by song results, the library, and the shared queue.
class SongRowText extends StatelessWidget {
  const SongRowText.title(
    this.text, {
    super.key,
    this.muted = false,
    this.maxLines,
  }) : _title = true;
  const SongRowText.metadata(this.text, {super.key})
    : _title = false,
      muted = true,
      maxLines = null;

  final String text;
  final bool muted;
  final int? maxLines;
  final bool _title;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final theme = Theme.of(context).textTheme;
    return Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: (_title ? theme.titleMedium : theme.bodySmall)?.copyWith(
        color: muted ? colors.muted : colors.text,
        fontWeight: _title ? FontWeight.w500 : null,
      ),
    );
  }
}

/// Keeps media and its fallback within the same rounded space.
class SongRowBadge extends StatelessWidget {
  const SongRowBadge(
    this.icon, {
    super.key,
    this.width = 36,
    this.thumbnailUrl = '',
  });

  final FaIconData icon;
  final double width;
  final String thumbnailUrl;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final fallback = Center(child: FaIcon(icon, size: 20, color: colors.cyan));
    return SizedBox(
      width: width,
      height: 36,
      child: thumbnailUrl.isEmpty
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(KokeSpace.sm),
              child: Image.network(
                thumbnailUrl,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                frameBuilder: (_, image, frame, _) => frame == null
                    ? fallback
                    : ColoredBox(color: colors.surfaceAlt, child: image),
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
    );
  }
}

class SongFavoriteButton extends StatelessWidget {
  const SongFavoriteButton({
    super.key,
    required this.isFavorite,
    required this.onPressed,
  });

  final bool isFavorite;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    return IconButton(
      tooltip: isFavorite ? 'Remove from Favorites' : 'Save to Favorites',
      isSelected: isFavorite,
      onPressed: onPressed,
      constraints: const BoxConstraints.tightFor(
        width: KokeButtons.target,
        height: KokeButtons.target,
      ),
      icon: AnimatedSwitcher(
        duration: KokeMotion.duration(context, KokeMotion.standard),
        child: FaIcon(
          isFavorite ? FontAwesomeIcons.solidHeart : FontAwesomeIcons.heart,
          key: ValueKey(isFavorite),
          color: onPressed == null
              ? Theme.of(context).disabledColor
              : isFavorite
              ? colors.cyan
              : colors.muted,
          size: 21,
        ),
      ),
    );
  }
}

/// Gives titles more width when a wide action group would squeeze the text.
class SongCardLayout extends StatelessWidget {
  static const songbookInlineWidth = 240.0;

  const SongCardLayout({
    super.key,
    this.leading,
    required this.details,
    required this.actions,
    this.minInlineWidth = 0,
  });

  final Widget? leading;
  final Widget details;
  final Widget actions;
  final double minInlineWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final actionsBelow =
          constraints.maxWidth < minInlineWidth ||
          MediaQuery.textScalerOf(context).scale(16) >= 28;
      final row = Row(
        children: [
          if (leading case final badge?) ...[
            badge,
            const SizedBox(width: KokeSpace.sm),
          ],
          Expanded(child: details),
          if (!actionsBelow) ...[const SizedBox(width: KokeSpace.sm), actions],
        ],
      );
      if (!actionsBelow) return row;
      return Column(
        children: [
          row,
          const SizedBox(height: KokeSpace.xs),
          Align(alignment: Alignment.centerRight, child: actions),
        ],
      );
    },
  );
}
