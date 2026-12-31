import 'package:material_ui/material_ui.dart';

import 'songbook_repository.dart';
import 'songbook_section.dart';
import '../koke_theme.dart';
import '../koke_ui_tokens.dart';

/// A scrollable, phone-sized presentation of the existing offline songbook.
/// Selecting a song returns its metadata to the caller; this route never queues.
class SongbookModal extends StatelessWidget {
  const SongbookModal({
    super.key,
    this.openRepository,
    this.initialCategory = 'All',
    this.onUserActivity,
  });

  final Future<SongbookReader> Function()? openRepository;
  final String initialCategory;
  final VoidCallback? onUserActivity;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: KokeSpace.lg,
        vertical: KokeSpace.md,
      ),
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: KokeColors.of(context).background,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KokeSpace.xl),
        side: BorderSide(color: KokeColors.of(context).border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => onUserActivity?.call(),
        child: SizedBox.expand(
          child: SongbookSection(
            openRepository: openRepository,
            initialCategory: initialCategory,
            lazyRows: true,
            onClose: () => Navigator.of(context).pop(),
            onSelect: (entry) => Navigator.of(context).pop(entry),
          ),
        ),
      ),
    ),
  );
}
