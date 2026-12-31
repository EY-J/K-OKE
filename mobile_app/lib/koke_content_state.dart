import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

/// A compact, wrapping message that can sit in a list or inside a card.
class KokeContentState extends StatelessWidget {
  const KokeContentState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.error = false,
    this.searchCard = false,
    this.onRetry,
  }) : _libraryEmpty = false;

  const KokeContentState.libraryEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  }) : error = false,
       searchCard = false,
       onRetry = null,
       _libraryEmpty = true;

  final FaIconData icon;
  final String title;
  final String description;
  final bool error;
  final bool searchCard;
  final bool _libraryEmpty;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final text = Theme.of(context).textTheme;
    final iconSize = searchCard ? 20.0 : 24.0;
    final centeredIcon = searchCard || _libraryEmpty;
    final iconGap = centeredIcon ? KokeSpace.lg : KokeSpace.md;
    final retry = onRetry == null
        ? null
        : TextButton(onPressed: onRetry, child: const Text('Retry'));
    final message = Row(
      crossAxisAlignment: centeredIcon
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: FaIcon(
            icon,
            size: iconSize,
            color: error ? colors.errorText : colors.cyan,
          ),
        ),
        SizedBox(width: iconGap),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: text.titleMedium?.copyWith(color: colors.text),
              ),
              SizedBox(height: searchCard ? 6 : KokeSpace.xs),
              Text(
                description,
                style: text.bodyMedium?.copyWith(
                  color: colors.muted,
                  fontSize: centeredIcon ? 14 : null,
                ),
              ),
              if (!searchCard && retry != null) retry,
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: searchCard
          ? const EdgeInsets.all(KokeSpace.xl)
          : _libraryEmpty
          ? const EdgeInsets.fromLTRB(
              KokeSpace.sm,
              KokeSpace.lg,
              KokeSpace.sm,
              KokeSpace.xxl,
            )
          : const EdgeInsets.symmetric(vertical: KokeSpace.lg),
      child: Semantics(
        liveRegion: true,
        child: searchCard && retry != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  message,
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: iconSize + iconGap),
                    child: retry,
                  ),
                ],
              )
            : message,
      ),
    );
  }
}
