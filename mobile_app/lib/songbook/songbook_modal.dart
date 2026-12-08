import 'package:material_ui/material_ui.dart';

import 'songbook_repository.dart';
import 'songbook_section.dart';
import '../koke_theme.dart';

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
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => onUserActivity?.call(),
    child: Dialog.fullscreen(
      child: Scaffold(
        backgroundColor: KokeColors.of(context).background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 24),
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
        ),
      ),
    ),
  );
}
