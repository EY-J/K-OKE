import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'feasibility/shared_session.dart';
import 'queue_wait_estimate.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_skeleton.dart';
import 'songbook/songbook_repository.dart';
import 'songbook/song_display.dart';

typedef RemoteCommand = Future<void> Function(
  Future<SharedCommandResult> Function() action,
);

String remoteTime(int milliseconds) {
  final seconds = (milliseconds < 0 ? 0 : milliseconds) ~/ 1000;
  final minutes = seconds ~/ 60;
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  if (minutes < 60) return '$minutes:$remainder';
  return '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:$remainder';
}

/// Display-only projection. The TV queue record and singer metadata stay intact.
({String title, String metadata}) queueCardDisplay(
  SharedQueueItem item, {
  ({String title, String artist})? catalogMatch,
}) {
  final display = songDisplay(
    item.title,
    artist: item.artist,
    channel: item.channel,
    catalogMatch: catalogMatch,
  );
  return (
    title: display.title,
    metadata: display.artist.isNotEmpty
        ? display.artist
        : item.singerName.trim(),
  );
}

/// Split either video-title order only when the offline catalog confirms the
/// complete title/artist pair. An ambiguous pair remains unsplit.
({String title, String artist})? queueCatalogMatch(
  SharedQueueItem item,
  Iterable<SongbookEntry> entries,
) {
  if (item.artist.trim().isNotEmpty &&
      normalizeSongbookText(item.artist) !=
          normalizeSongbookText(item.channel)) {
    return null;
  }
  final parts = cleanSongVideoTitle(
    item.title,
    channel: item.channel,
  ).split(RegExp(r'\s+[-–—]\s+'));
  if (parts.length != 2 || parts.any((part) => part.trim().isEmpty)) {
    return null;
  }
  final first = normalizeSongbookText(parts.first);
  final second = normalizeSongbookText(parts.last);
  final matches = entries.where((entry) {
    final title = normalizeSongbookText(entry.title);
    final artist = normalizeSongbookText(entry.artist);
    return (title == first && artist == second) ||
        (title == second && artist == first);
  }).toList();
  final uniquePairs = matches
      .map(
        (entry) =>
            '${normalizeSongbookText(entry.title)}|${normalizeSongbookText(entry.artist)}',
      )
      .toSet();
  if (uniquePairs.length != 1) return null;
  final match = matches.first;
  // Platinum's source prints Wham without the punctuation in the artist name.
  final artist =
      normalizeSongbookText(match.title) == 'last christmas' &&
          normalizeSongbookText(match.artist) == 'wham'
      ? 'Wham!'
      : match.artist;
  return (title: match.title, artist: artist);
}

String _status(String value) => switch (value) {
  'playing' => 'Playing',
  'paused' || 'requested_pause' => 'Paused',
  'loading' || 'buffering' || 'requested_play' => 'Loading',
  'interrupted' => 'Interrupted',
  'error' => 'Playback error',
  _ => 'Idle',
};

bool _playEnabled(SharedSessionConnection session) {
  if (!session.canWrite) return false;
  if (session.playback.title == null) return session.upcoming.isNotEmpty;
  return const {
    'paused',
    'ended',
    'interrupted',
    'error',
  }.contains(session.playback.status);
}

class _RemoteConnectionMessage {
  const _RemoteConnectionMessage(
    this.title,
    this.description,
    this.icon, {
    this.action,
    this.progress = false,
    this.failure = false,
  });

  final String title;
  final String description;
  final IconData icon;
  final String? action;
  final bool progress;
  final bool failure;

  static _RemoteConnectionMessage? forSession(SharedSessionConnection session) {
    if (session.canWrite) return null;
    final error = session.error?.toLowerCase() ?? '';
    final securityFailure =
        session.state == 'secure re-pair required' ||
        session.state == 'rejected' ||
        session.state == 'session ended' ||
        RegExp(
          r'certificate|identity|credential|revok|expir|authentication|authorization|unauthorized|\bpin\b|pinning|invitation|session ended',
        ).hasMatch(error);
    if (securityFailure) {
      return const _RemoteConnectionMessage(
        'Secure connection needs attention',
        'Open Connection and join again with a fresh TV invitation.',
        Icons.verified_user_outlined,
        action: 'Open Connection',
        failure: true,
      );
    }
    if (session.state == 'joined') {
      if (error.isNotEmpty) {
        return const _RemoteConnectionMessage(
          'Unable to sync with TV',
          'Open Connection to refresh the latest TV playback state.',
          Icons.sync_problem_rounded,
          action: 'Open Connection',
          failure: true,
        );
      }
      if (!session.hasAuthoritativeSnapshot) {
        return const _RemoteConnectionMessage(
          'Syncing with TV...',
          'Waiting for the latest playback state from your TV.',
          Icons.sync_rounded,
          action: 'Open Connection',
          progress: true,
        );
      }
      return const _RemoteConnectionMessage(
        'Shared controls unavailable',
        'TV shared controls are awaiting owner activation.',
        Icons.tv_off_rounded,
      );
    }
    if (error.isNotEmpty) {
      return const _RemoteConnectionMessage(
        'Unable to connect',
        'Make sure your phone and TV are connected to the same Wi-Fi network.',
        Icons.wifi_off_rounded,
        action: 'Open Connection',
        failure: true,
      );
    }
    if (session.state == 'reconnecting' || session.state == 'joining') {
      return const _RemoteConnectionMessage(
        'Reconnecting to TV...',
        'Make sure your TV is turned on and connected to Wi-Fi.',
        Icons.wifi_find_rounded,
        progress: true,
      );
    }
    return const _RemoteConnectionMessage(
      'TV not connected',
      'Connect to your TV to start controlling playback.',
      Icons.tv_off_rounded,
      action: 'Connect to TV',
    );
  }
}

Future<bool> _confirmClear(BuildContext context, {int? remoteCount}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          remoteCount == null
              ? 'Clear upcoming queue?'
              : 'Clear upcoming songs?',
        ),
        content: Text(
          remoteCount == null
              ? 'Are you sure you want to remove all upcoming songs?'
              : 'Remove $remoteCount upcoming ${remoteCount == 1 ? 'song' : 'songs'}? '
                    'The current song will keep playing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(remoteCount == null ? 'CANCEL' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(remoteCount == null ? 'CLEAR QUEUE' : 'Clear upcoming'),
          ),
        ],
      ),
    ) ??
    false;

Widget _action({
  required BuildContext context,
  required Key key,
  required IconData icon,
  required String label,
  required bool enabled,
  required VoidCallback onTap,
  double height = 78,
  Color? accent,
  bool stopStyle = false,
}) {
  final colors = KokeColors.of(context);
  final baseStyle = OutlinedButton.styleFrom(
    minimumSize: Size.fromHeight(height),
    foregroundColor: accent ?? colors.remoteSecondaryIcon,
    backgroundColor: colors.surface,
    side: BorderSide(color: colors.border),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
  );
  final style = stopStyle
      ? baseStyle.copyWith(
          animationDuration: KokeMotion.duration(
            context,
            KokeButtonFeedback.transition,
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.disabled)) {
              return colors.stopDisabledSurface;
            }
            return states.contains(WidgetState.pressed)
                ? colors.stopPressedSurface
                : colors.stopSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (states) => states.contains(WidgetState.disabled)
                ? colors.stopDisabledForeground
                : colors.stopForeground,
          ),
          side: WidgetStateProperty.resolveWith<BorderSide?>(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? colors.stopDisabledBorder
                  : colors.stopBorder,
            ),
          ),
          overlayColor: KokeButtonFeedback.overlay(colors.stopForeground),
        )
      : baseStyle;
  return KokePressScale(
    enabled: enabled,
    child: OutlinedButton(
      key: key,
      onPressed: enabled ? onTap : null,
      style: style,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 23),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    ),
  );
}

class PhoneRemoteScreen extends StatefulWidget {
  const PhoneRemoteScreen({
    super.key,
    required this.session,
    required this.onCommand,
    required this.onOpenQueue,
    required this.onClose,
    this.onOpenConnection,
  });

  final SharedSessionConnection session;
  final RemoteCommand onCommand;
  final VoidCallback onOpenQueue;
  final VoidCallback onClose;
  final Future<void> Function()? onOpenConnection;

  @override
  State<PhoneRemoteScreen> createState() => _PhoneRemoteScreenState();
}

class _PhoneRemoteScreenState extends State<PhoneRemoteScreen> {
  bool busy = false;
  bool openingConnection = false;

  Future<void> openConnection() async {
    if (openingConnection || widget.onOpenConnection == null) return;
    openingConnection = true;
    try {
      await widget.onOpenConnection!();
    } finally {
      openingConnection = false;
    }
  }

  Widget connectionCard(
    BuildContext context,
    _RemoteConnectionMessage message,
  ) {
    final colors = KokeColors.of(context);
    final accent = message.failure ? colors.errorText : colors.cyan;
    return Container(
      key: const Key('remote_connection_status'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(message.icon, color: accent, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: colors.text),
                ),
                const SizedBox(height: 3),
                Text(
                  message.description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.muted),
                ),
                if (message.progress) ...[
                  const SizedBox(height: 9),
                  SizedBox(
                    width: 90,
                    child: LinearProgressIndicator(
                      key: const Key('remote_connection_progress'),
                      value: KokeMotion.reduced(context) ? 0.5 : null,
                      minHeight: 2,
                      color: colors.cyan,
                      backgroundColor: colors.surfaceAlt,
                    ),
                  ),
                ],
                if (message.action != null &&
                    widget.onOpenConnection != null) ...[
                  const SizedBox(height: 9),
                  TextButton(
                    key: const Key('remote_open_connection'),
                    onPressed: openConnection,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.cyan,
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                    ),
                    child: Text(message.action!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> send(Future<SharedCommandResult> Function() action) async {
    if (busy || !widget.session.canWrite) return;
    setState(() => busy = true);
    try {
      await widget.onCommand(action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.session,
    builder: (context, _) {
      final session = widget.session;
      final playback = session.playback;
      final connected = session.state == 'joined';
      final authoritative = connected && session.hasAuthoritativeSnapshot;
      final connectionMessage = _RemoteConnectionMessage.forSession(session);
      final current = authoritative && playback.title != null;
      final awaitingSnapshot =
          session.credential != null &&
          !session.hasAuthoritativeSnapshot &&
          playback.title == null &&
          session.upcoming.isEmpty &&
          const {'joining', 'reconnecting', 'joined'}.contains(session.state);
      final playing = current && playback.status == 'playing';
      final progress = current && playback.durationMs > 0
          ? (playback.positionMs / playback.durationMs)
                .clamp(0.0, 1.0)
                .toDouble()
          : 0.0;
      return Scaffold(
        backgroundColor: KokeColors.of(context).background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Close remote',
                        onPressed: widget.onClose,
                        icon: Icon(Icons.close_rounded),
                      ),
                      Icon(
                        Icons.tv_rounded,
                        color: KokeColors.of(context).cyan,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'TV Remote',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      Icon(
                        Icons.circle_rounded,
                        size: 10,
                        color: connected
                            ? KokeColors.of(context).cyan
                            : KokeColors.of(context).muted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        connected ? 'Connected' : 'Offline',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: connected
                              ? KokeColors.of(context).cyan
                              : KokeColors.of(context).muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  KokeStateTransition(
                    stateKey: current
                        ? (playback.playbackId ?? 'current-song')
                        : awaitingSnapshot
                        ? 'awaiting-snapshot'
                        : 'no-current-song',
                    child: awaitingSnapshot
                        ? const KokeSkeletonRows(
                            count: 1,
                            kind: KokeSkeletonKind.queue,
                          )
                        : Container(
                            key: const Key('remote_now_playing'),
                            constraints: const BoxConstraints(minHeight: 104),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: KokeColors.of(context).surface,
                              borderRadius: BorderRadius.circular(17),
                              border: Border.all(
                                color: KokeColors.of(context).border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: KokeColors.of(context).surfaceAlt,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    Icons.music_note_rounded,
                                    color: KokeColors.of(context).highlight,
                                    size: 27,
                                  ),
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'NOW PLAYING',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: KokeColors.of(context)
                                                  .muted,
                                            ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        current
                                            ? playback.title!
                                            : 'Nothing is playing',
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: KokeColors.of(context)
                                                  .text,
                                            ),
                                      ),
                                      if (current &&
                                          (playback.artist.isNotEmpty ||
                                              playback.channel.isNotEmpty))
                                        Text(
                                          playback.artist.isNotEmpty
                                              ? playback.artist
                                              : playback.channel,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: KokeColors.of(context)
                                                    .muted,
                                              ),
                                        ),
                                      if (authoritative &&
                                          !current &&
                                          session.upcoming.isNotEmpty)
                                        Text(
                                          '${session.upcoming.length} ${session.upcoming.length == 1 ? 'song' : 'songs'} in queue',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: KokeColors.of(context)
                                                    .muted,
                                              ),
                                        ),
                                      if (current)
                                        KokeStateTransition(
                                          stateKey: playback.status,
                                          child: Text(
                                            _status(playback.status),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      playback.status == 'error'
                                                      ? KokeColors.of(context)
                                                            .errorText
                                                      : KokeColors.of(context)
                                                            .cyan,
                                                ),
                                          ),
                                        ),
                                      if (current &&
                                          const {
                                            'loading',
                                            'buffering',
                                            'requested_play',
                                          }.contains(playback.status))
                                        Padding(
                                          padding: EdgeInsets.only(top: 5),
                                          child: SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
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
                  const SizedBox(height: 15),
                  Container(
                    key: const Key('remote_progress'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: KokeColors.of(context).surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Text(
                          current ? remoteTime(playback.positionMs) : '0:00',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: KokeColors.of(context).muted),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TweenAnimationBuilder<double>(
                            duration: KokeMotion.duration(
                              context,
                              KokeMotion.standard,
                            ),
                            tween: Tween(begin: 0, end: progress),
                            builder: (context, value, _) =>
                                LinearProgressIndicator(
                                  value: value,
                                  minHeight: 6,
                                  color: current
                                      ? KokeColors.of(context).cyan
                                      : KokeColors.of(context).muted,
                                  backgroundColor: KokeColors.of(context)
                                      .surfaceAlt,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          current ? remoteTime(playback.durationMs) : '0:00',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: KokeColors.of(context).muted),
                        ),
                      ],
                    ),
                  ),
                  if (connectionMessage != null)
                    connectionCard(context, connectionMessage),
                  const SizedBox(height: 22),
                  Row(
                    key: const Key('remote_primary_controls'),
                    children: [
                      Expanded(
                        child: _action(
                          context: context,
                          key: const Key('remote_replay'),
                          icon: Icons.replay_rounded,
                          label: 'Restart',
                          height: 82,
                          enabled: session.canWrite && current && !busy,
                          onTap: () => send(session.replay),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: KokePressScale(
                          enabled: !busy && session.canWrite,
                          child: FilledButton(
                            key: const Key('remote_play_pause'),
                            onPressed:
                                !busy &&
                                    (playing
                                        ? session.canWrite
                                        : _playEnabled(session))
                                ? () => send(
                                    playing ? session.pause : session.play,
                                  )
                                : null,
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              backgroundColor: KokeColors.of(context).cyan,
                              foregroundColor: KokeColors.of(context)
                                  .background,
                              padding: EdgeInsets.zero,
                            ),
                            child: AnimatedSwitcher(
                              duration: KokeMotion.duration(
                                context,
                                KokeMotion.fast,
                              ),
                              child: Icon(
                                key: ValueKey(playing),
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                size: 34,
                                semanticLabel: playing ? 'Pause' : 'Play',
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _action(
                          context: context,
                          key: const Key('remote_next'),
                          icon: Icons.skip_next_rounded,
                          label: 'Next',
                          height: 82,
                          enabled:
                              session.canWrite &&
                              session.upcoming.isNotEmpty &&
                              !busy,
                          onTap: () => send(session.next),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    key: const Key('remote_secondary_controls'),
                    children: [
                      Expanded(
                        child: _action(
                          context: context,
                          key: const Key('remote_seek_back'),
                          icon: Icons.fast_rewind_rounded,
                          label: '-10 sec',
                          enabled:
                              session.canWrite &&
                              current &&
                              playback.durationMs > 0 &&
                              !busy,
                          onTap: () => send(() => session.seek(-10000)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _action(
                          context: context,
                          key: const Key('remote_stop'),
                          icon: Icons.stop_rounded,
                          label: 'Stop',
                          stopStyle: true,
                          enabled: session.canWrite && current && !busy,
                          onTap: () => send(session.stop),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _action(
                          context: context,
                          key: const Key('remote_seek_forward'),
                          icon: Icons.fast_forward_rounded,
                          label: '+10 sec',
                          enabled:
                              session.canWrite &&
                              current &&
                              playback.durationMs > 0 &&
                              !busy,
                          onTap: () => send(() => session.seek(10000)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: KokePressScale(
                      child: OutlinedButton.icon(
                        key: const Key('remote_open_queue'),
                        onPressed: widget.onOpenQueue,
                        icon: Icon(Icons.queue_music_rounded, size: 20),
                        label: AnimatedSwitcher(
                          duration: KokeMotion.duration(
                            context,
                            KokeMotion.fast,
                          ),
                          child: Text(
                            'OPEN QUEUE (${authoritative ? session.upcoming.length : 0})',
                            key: ValueKey(
                              authoritative ? session.upcoming.length : 0,
                            ),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          foregroundColor: KokeColors.of(context).cyan,
                          side: BorderSide(
                            color: KokeColors.of(context).border,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class PhoneQueueScreen extends StatefulWidget {
  const PhoneQueueScreen({
    super.key,
    required this.session,
    required this.onCommand,
    required this.onClose,
    this.openRepository,
    this.durationLookup,
    this.durationCache,
  });

  final SharedSessionConnection session;
  final RemoteCommand onCommand;
  final VoidCallback onClose;
  final Future<SongbookReader> Function()? openRepository;
  final QueueDurationLookup? durationLookup;
  final QueueDurationCache? durationCache;

  @override
  State<PhoneQueueScreen> createState() => _PhoneQueueScreenState();
}

class _PhoneQueueScreenState extends State<PhoneQueueScreen>
    with WidgetsBindingObserver {
  bool busy = false;
  List<String>? dragOrder;
  String? draggedEntryId;
  Future<SongbookReader>? _repository;
  final _catalogMatches =
      <(String, String), ({String title, String artist})?>{};
  final _catalogPending = <(String, String)>{};
  final _durations = <String, int>{};
  final _durationFailures = <String, DateTime>{};
  bool _durationRequestInFlight = false;
  Timer? _estimateTick;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_resolveMissingMetadata);
    _resolveMissingMetadata();
  }

  @override
  void didUpdateWidget(covariant PhoneQueueScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_resolveMissingMetadata);
      widget.session.addListener(_resolveMissingMetadata);
      _resolveMissingMetadata();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _estimateTick?.cancel();
    widget.session.removeListener(_resolveMissingMetadata);
    final repository = _repository;
    if (repository != null) {
      unawaited(repository.then((reader) => reader.close()).catchError((_) {}));
    }
    super.dispose();
  }

  void _resolveMissingMetadata() {
    _updateEstimateTick();
    _refreshDurations();
    if (widget.openRepository == null) return;
    for (final item in widget.session.upcoming) {
      final key = (item.title, item.channel);
      if (_catalogMatches.containsKey(key) || _catalogPending.contains(key)) {
        continue;
      }
      if (item.artist.trim().isNotEmpty &&
          normalizeSongbookText(item.artist) !=
              normalizeSongbookText(item.channel)) {
        continue;
      }
      final cleanedTitle = cleanSongVideoTitle(
        item.title,
        channel: item.channel,
      );
      if (cleanedTitle.split(RegExp(r'\s+[-–—]\s+')).length != 2) continue;
      _catalogPending.add(key);
      unawaited(_resolveCatalogPair(item, key, cleanedTitle));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateEstimateTick();
  }

  void _updateEstimateTick() {
    final session = widget.session;
    final needed =
        _foreground &&
        session.state == 'joined' &&
        session.playback.status == 'playing' &&
        session.playback.durationMs > 0 &&
        session.upcoming.any((item) => item.addedById == session.participantId);
    if (!needed) {
      _estimateTick?.cancel();
      _estimateTick = null;
    } else {
      _estimateTick ??= Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _refreshDurations() {
    final cache = widget.durationLookup == null ? widget.durationCache : null;
    if (cache != null) {
      _durations
        ..clear()
        ..addAll(
          cache.currentDurations(
            widget.session.upcoming.map((item) => item.videoId),
          ),
        );
    }
    if (_durationRequestInFlight || widget.session.state != 'joined') {
      return;
    }
    final session = widget.session;
    if (session.participantId == null ||
        !session.upcoming.any(
          (item) => item.addedById == session.participantId,
        )) {
      return;
    }
    final now = DateTime.now();
    final ids = session.upcoming
        .map((item) => item.videoId)
        .toSet()
        .where(
          (id) =>
              !_durations.containsKey(id) &&
              (_durationFailures[id] == null ||
                  now.difference(_durationFailures[id]!) >=
                      const Duration(minutes: 10)),
        )
        .toList();
    if (ids.isEmpty) {
      return;
    }
    _durationRequestInFlight = true;
    unawaited(() async {
      Map<String, int> found;
      try {
        found =
            await (widget.durationLookup ??
                cache?.lookup ??
                YouTubeQueueDurationLookup().call)(ids);
      } catch (_) {
        found = const {};
      }
      if (!mounted) return;
      setState(() {
        for (final id in ids) {
          final duration = found[id];
          if (duration != null && duration > 0) {
            _durations[id] = duration;
            _durationFailures.remove(id);
          } else {
            _durationFailures[id] = DateTime.now();
          }
        }
      });
      _durationRequestInFlight = false;
      _refreshDurations();
    }());
  }

  Future<void> _resolveCatalogPair(
    SharedQueueItem item,
    (String, String) key,
    String cleanedTitle,
  ) async {
    ({String title, String artist})? match;
    try {
      final repository = await (_repository ??= widget.openRepository!());
      final candidates = await repository.browse(
        category: 'All',
        query: cleanedTitle,
      );
      match = queueCatalogMatch(item, candidates);
    } catch (_) {
      // An unavailable local catalog must not block the authoritative queue.
    }
    if (!mounted) return;
    setState(() {
      _catalogPending.remove(key);
      _catalogMatches[key] = match;
    });
  }

  Future<void> send(Future<SharedCommandResult> Function() action) async {
    if (busy || !widget.session.canWrite) return;
    setState(() => busy = true);
    try {
      await widget.onCommand(action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> clear() async {
    final count = widget.session.upcoming.length;
    if (!widget.session.canWrite || busy || count == 0) return;
    if (await _confirmClear(context) && mounted) {
      SharedCommandResult? result;
      try {
        await send(() async {
          result = await widget.session.clearUpcoming();
          return result!;
        });
        if (mounted && result != null) {
          if (result!.accepted) {
            KokeNotice.show(
              context,
              tone: KokeNoticeTone.success,
              content: const Text(
                'Queue cleared',
                maxLines: 1,
                softWrap: false,
              ),
            );
          } else {
            KokeNotice.showMessage(
              context,
              tone: KokeNoticeTone.error,
              title: 'Could not clear queue',
              detail: 'Please try again.',
            );
          }
        }
      } catch (_) {
        if (mounted) {
          KokeNotice.showMessage(
            context,
            tone: KokeNoticeTone.error,
            title: 'Could not clear queue',
            detail: 'Please try again.',
          );
        }
      }
    }
  }

  void startDrag(int index) {
    dragOrder = widget.session.upcoming.map((item) => item.id).toList();
    draggedEntryId = dragOrder![index];
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    final original = dragOrder;
    final dragged = draggedEntryId;
    dragOrder = null;
    draggedEntryId = null;
    if (busy ||
        !widget.session.canWrite ||
        original == null ||
        dragged == null) {
      return;
    }
    final current = widget.session.upcoming.map((item) => item.id).toList();
    if (current.length != original.length ||
        !current.indexed.every((pair) => pair.$2 == original[pair.$1])) {
      KokeNotice.showMessage(
        context,
        tone: KokeNoticeTone.warning,
        title: 'Queue changed on TV',
        detail: 'Try moving the song again.',
      );
      return;
    }
    if (oldIndex < 0 ||
        oldIndex >= original.length ||
        original[oldIndex] != dragged ||
        newIndex < 0 ||
        newIndex >= original.length ||
        oldIndex == newIndex) {
      return;
    }
    final ids = List<String>.of(original)..removeAt(oldIndex);
    ids.insert(newIndex, dragged);
    await send(() => widget.session.reorderUpcoming(ids));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.session,
    builder: (context, _) {
      final session = widget.session;
      final playback = session.playback;
      final currentDisplay = playback.title == null
          ? null
          : songDisplay(
              playback.title!,
              artist: playback.artist,
              channel: playback.channel,
            );
      final currentArtist = currentDisplay == null
          ? ''
          : (currentDisplay.artist.isNotEmpty
                ? currentDisplay.artist
                : playback.singerName.trim());
      final durations =
          (widget.durationLookup == null ? widget.durationCache : null)
              ?.currentDurations(
                session.upcoming.map((item) => item.videoId),
              ) ??
          _durations;
      final awaitingSnapshot =
          session.credential != null &&
          !session.hasAuthoritativeSnapshot &&
          playback.title == null &&
          session.upcoming.isEmpty &&
          const {'joining', 'reconnecting', 'joined'}.contains(session.state);
      return Scaffold(
        backgroundColor: KokeColors.of(context).background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Close queue',
                          onPressed: widget.onClose,
                          icon: Icon(Icons.close_rounded),
                        ),
                        Icon(
                          Icons.queue_music_rounded,
                          color: KokeColors.of(context).cyan,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Queue',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                      child: CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: SizedBox(
                              width: double.infinity,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  KokeStateTransition(
                                    stateKey:
                                        playback.playbackId ??
                                        'no-current-song',
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: KokeColors.of(context).surface,
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(
                                          color: playback.title == null
                                              ? KokeColors.of(context).border
                                              : KokeColors.of(context).cyan,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.music_note_rounded,
                                            color: KokeColors.of(context)
                                                .highlight,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'NOW PLAYING',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color:
                                                            playback.title ==
                                                                null
                                                            ? KokeColors.of(
                                                                context,
                                                              ).muted
                                                            : KokeColors.of(
                                                                context,
                                                              ).cyan,
                                                      ),
                                                ),
                                                Text(
                                                  currentDisplay?.title ??
                                                      'Nothing is playing',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        color:
                                                            playback.title ==
                                                                null
                                                            ? KokeColors.of(
                                                                context,
                                                              ).muted
                                                            : KokeColors.of(
                                                                context,
                                                              ).text,
                                                      ),
                                                ),
                                                if (currentArtist.isNotEmpty)
                                                  Text(
                                                    currentArtist,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: KokeColors.of(
                                                            context,
                                                          ).muted,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (playback.title != null) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              remoteTime(playback.positionMs),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: KokeColors.of(
                                                      context,
                                                    ).muted,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    key: const Key('queue_up_next_header'),
                                    width: double.infinity,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'UP NEXT',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleLarge,
                                                ),
                                              ),
                                              if (session
                                                  .upcoming
                                                  .isNotEmpty) ...[
                                                const SizedBox(width: 8),
                                                AnimatedSwitcher(
                                                  key: const Key(
                                                    'queue_count_badge',
                                                  ),
                                                  duration: KokeMotion.duration(
                                                    context,
                                                    KokeMotion.fast,
                                                  ),
                                                  child: Container(
                                                    key: ValueKey(
                                                      session.upcoming.length,
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 3,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: KokeColors.of(
                                                        context,
                                                      ).surfaceAlt,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            9,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '${session.upcoming.length}',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color:
                                                                KokeColors.of(
                                                                  context,
                                                                ).cyan,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (session.upcoming.isNotEmpty)
                                          const SizedBox(width: 8),
                                        if (session.upcoming.isNotEmpty)
                                          SizedBox(
                                            width: 104,
                                            child: TextButton(
                                              key: const Key('queue_clear_all'),
                                              onPressed:
                                                  session.canWrite && !busy
                                                  ? clear
                                                  : null,
                                              style: TextButton.styleFrom(
                                                minimumSize: const Size(0, 48),
                                                padding: const EdgeInsets.only(
                                                  left: 4,
                                                ),
                                                foregroundColor: KokeColors.of(
                                                  context,
                                                ).errorText,
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.end,
                                                children: [
                                                  Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    size: 18,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        'Clear all',
                                                        maxLines: 1,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelLarge,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  KokeStateTransition(
                                    stateKey: awaitingSnapshot
                                        ? 'queue-loading'
                                        : session.upcoming.isEmpty
                                        ? 'queue-empty'
                                        : 'queue-filled',
                                    child: awaitingSnapshot
                                        ? const KokeSkeletonRows(
                                            count: 3,
                                            kind: KokeSkeletonKind.queue,
                                          )
                                        : session.upcoming.isEmpty
                                        ? Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 22,
                                            ),
                                            child: Text(
                                              'No upcoming songs',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: KokeColors.of(
                                                      context,
                                                    ).muted,
                                                  ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverReorderableList(
                            itemCount: session.upcoming.length,
                            onReorderStart: startDrag,
                            onReorderItem: (oldIndex, newIndex) =>
                                unawaited(reorder(oldIndex, newIndex)),
                            itemBuilder: (context, index) {
                              final item = session.upcoming[index];
                              final own =
                                  session.participantId != null &&
                                  item.addedById.isNotEmpty &&
                                  item.addedById == session.participantId;
                              final display = queueCardDisplay(
                                item,
                                catalogMatch:
                                    _catalogMatches[(item.title, item.channel)],
                              );
                              return Container(
                                key: Key('queue_item_${item.id}'),
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: KokeColors.of(context).surface,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      key: Key('queue_number_${item.id}'),
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: KokeColors.of(context)
                                            .surfaceAlt,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        '${index + 1}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: KokeColors.of(context)
                                                  .highlight,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        key: Key('queue_details_${item.id}'),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            key: Key('queue_title_${item.id}'),
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Flexible(
                                                fit: FlexFit.loose,
                                                child: Text(
                                                  display.title,
                                                  maxLines: 3,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                              ),
                                              if (own)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 6,
                                                        top: 2,
                                                      ),
                                                  child: Container(
                                                    key: Key(
                                                      'queue_you_${item.id}',
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 4,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          KokeColors.of(context)
                                                              .connected
                                                              .withValues(
                                                                alpha: 0.14,
                                                              ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            5,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      'YOU',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color:
                                                                KokeColors.of(
                                                                  context,
                                                                ).connected,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (display.metadata.isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            Text(
                                              display.metadata,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: KokeColors.of(
                                                      context,
                                                    ).muted,
                                                  ),
                                            ),
                                          ],
                                          if (own) ...[
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                Icon(
                                                  Icons.schedule_rounded,
                                                  size: 13,
                                                  color: KokeColors.of(context)
                                                      .muted,
                                                ),
                                                const SizedBox(width: 4),
                                                Flexible(
                                                  child: Text(
                                                    queueWaitLabel(
                                                      queue: session.upcoming,
                                                      targetId: item.id,
                                                      playback: playback,
                                                      durations: durations,
                                                      now: DateTime.now(),
                                                      connected: session
                                                          .hasAuthoritativeSnapshot,
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: KokeColors.of(
                                                            context,
                                                          ).muted,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      key: Key('queue_actions_${item.id}'),
                                      width: own ? 100 : 48,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          ReorderableDragStartListener(
                                            index: index,
                                            enabled:
                                                session.canWrite &&
                                                !busy &&
                                                session.upcoming.length > 1,
                                            child: Tooltip(
                                              message: 'Drag to reorder',
                                              child: SizedBox(
                                                key: Key(
                                                  'queue_drag_${item.id}',
                                                ),
                                                width: 48,
                                                height: 48,
                                                child: Center(
                                                  child: Icon(
                                                    Icons.drag_handle_rounded,
                                                    size: 20,
                                                    color: KokeColors.of(
                                                      context,
                                                    ).muted,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (own) ...[
                                            const SizedBox(width: 4),
                                            IconButton(
                                              tooltip: 'Remove your song',
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                    width: 48,
                                                    height: 48,
                                                  ),
                                              padding: EdgeInsets.zero,
                                              icon: Icon(
                                                Icons.delete_outline_rounded,
                                                size: 20,
                                                color: KokeColors.of(context)
                                                    .errorText,
                                              ),
                                              onPressed:
                                                  session.canWrite && !busy
                                                  ? () => send(
                                                      () => session
                                                          .removeUpcoming(
                                                            item.id,
                                                          ),
                                                    )
                                                  : null,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
