import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'connection_modal.dart' show ConnectionPhase;
import 'feasibility/shared_session.dart';
import 'queue_wait_estimate.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_skeleton.dart';
import 'koke_content_state.dart';
import 'koke_ui_tokens.dart';
import 'song_row.dart';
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
  return (title: display.title, metadata: display.artist);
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
  final FaIconData icon;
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
        FontAwesomeIcons.shieldHalved,
        action: 'Open Connection',
        failure: true,
      );
    }
    if (session.state == 'joined') {
      if (error.isNotEmpty) {
        return const _RemoteConnectionMessage(
          'Unable to sync with TV',
          'Open Connection to refresh the latest TV playback state.',
          FontAwesomeIcons.triangleExclamation,
          action: 'Open Connection',
          failure: true,
        );
      }
      if (!session.hasAuthoritativeSnapshot) {
        return const _RemoteConnectionMessage(
          'Syncing with TV...',
          'Waiting for the latest playback state from your TV.',
          FontAwesomeIcons.arrowsRotate,
          action: 'Open Connection',
          progress: true,
        );
      }
      return const _RemoteConnectionMessage(
        'Shared controls unavailable',
        'TV shared controls are awaiting owner activation.',
        FontAwesomeIcons.plugCircleXmark,
      );
    }
    if (error.isNotEmpty) {
      return const _RemoteConnectionMessage(
        'Unable to connect',
        'Make sure your phone and TV are connected to the same Wi-Fi network.',
        FontAwesomeIcons.linkSlash,
        action: 'Open Connection',
        failure: true,
      );
    }
    final phase = ConnectionPhase.from(session);
    if (phase == ConnectionPhase.reconnecting ||
        phase == ConnectionPhase.connecting) {
      return _RemoteConnectionMessage(
        phase == ConnectionPhase.connecting
            ? 'Connecting to TV...'
            : 'Reconnecting to TV...',
        'Make sure your TV is turned on and connected to Wi-Fi.',
        FontAwesomeIcons.wifi,
        progress: true,
      );
    }
    return const _RemoteConnectionMessage(
      'TV not connected',
      'Connect to your TV to start controlling playback.',
      FontAwesomeIcons.plugCircleXmark,
      action: 'Connect to TV',
    );
  }
}

Future<bool> _confirmClear(BuildContext context, {int? remoteCount}) async =>
    await showKokeDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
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
            style: KokeButtons.destructiveFilled(dialog),
            child: Text(remoteCount == null ? 'CLEAR QUEUE' : 'Clear upcoming'),
          ),
        ],
      ),
    ) ??
    false;

Widget _action({
  required BuildContext context,
  required Key key,
  required FaIconData icon,
  required String label,
  required bool enabled,
  required VoidCallback onTap,
  bool stopStyle = false,
}) {
  final colors = KokeColors.of(context);
  final accent = stopStyle ? colors.stopForeground : colors.remoteSecondaryIcon;
  return KokePressScale(
    enabled: enabled,
    child: TextButton(
      key: key,
      onPressed: enabled ? onTap : null,
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(KokeButtons.target),
        foregroundColor: accent,
        disabledForegroundColor: stopStyle
            ? colors.stopDisabledForeground
            : colors.muted.withValues(alpha: 0.65),
        backgroundColor: Colors.transparent,
        padding: const EdgeInsets.symmetric(
          horizontal: KokeSpace.xs,
          vertical: KokeSpace.sm,
        ),
      ).copyWith(overlayColor: KokeButtonFeedback.overlay(accent)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(icon, size: 23),
          const SizedBox(height: KokeSpace.xs),
          Text(label, textAlign: TextAlign.center),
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

  Widget connectionPrompt(
    BuildContext context,
    _RemoteConnectionMessage message,
  ) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final accent = message.failure ? colors.errorText : colors.cyan;
    return Column(
      key: const Key('remote_connection_status'),
      children: [
        FaIcon(message.icon, size: 30, color: accent),
        const SizedBox(height: KokeSpace.lg),
        Text(
          message.title,
          textAlign: TextAlign.center,
          style: type.titleLarge?.copyWith(color: colors.text),
        ),
        const SizedBox(height: KokeSpace.sm),
        Text(
          message.description,
          textAlign: TextAlign.center,
          style: type.bodyMedium?.copyWith(color: colors.muted),
        ),
        if (message.progress) ...[
          const SizedBox(height: KokeSpace.lg),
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
        if (message.action != null && widget.onOpenConnection != null) ...[
          const SizedBox(height: KokeSpace.lg),
          FilledButton(
            key: const Key('remote_open_connection'),
            onPressed: openConnection,
            child: Text(message.action!, textAlign: TextAlign.center),
          ),
        ],
      ],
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
      final playing = current && playback.status == 'playing';
      final canPlayPause =
          !busy && (playing ? session.canWrite : _playEnabled(session));
      final canAdvance = session.canWrite && session.upcoming.isNotEmpty;
      final canSeek = session.canWrite && current && playback.durationMs > 0;
      final queueCount = authoritative ? session.upcoming.length : 0;
      final artist = playback.artist.isNotEmpty
          ? playback.artist
          : playback.channel;
      final singer = playback.singerName.trim();
      final progress = current && playback.durationMs > 0
          ? (playback.positionMs / playback.durationMs)
                .clamp(0.0, 1.0)
                .toDouble()
          : 0.0;
      final colors = KokeColors.of(context);
      final type = Theme.of(context).textTheme;
      final secondary = type.bodyMedium?.copyWith(color: colors.muted);
      final phase = ConnectionPhase.from(session);
      final (statusLabel, dotColor) = switch (phase) {
        ConnectionPhase.connected => ('Connected', colors.connected),
        ConnectionPhase.connecting || ConnectionPhase.reconnecting => (
          phase.label,
          KokeNotice.accent(KokeNoticeTone.warning, colors: colors),
        ),
        ConnectionPhase.notPaired ||
        ConnectionPhase.pairedOffline => ('Offline', colors.muted),
      };
      final stackedHeader = MediaQuery.textScalerOf(context).scale(16) >= 24;
      final status = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(FontAwesomeIcons.solidCircle, size: 7, color: dotColor),
          const SizedBox(width: KokeSpace.sm),
          Flexible(
            child: Text(
              statusLabel,
              style: type.labelMedium?.copyWith(color: colors.muted),
            ),
          ),
        ],
      );
      return Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  KokeSpace.xl,
                  KokeSpace.sm,
                  KokeSpace.xl,
                  KokeSpace.xxl,
                ),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: widget.onClose,
                        icon: FaIcon(
                          Directionality.of(context) == TextDirection.rtl
                              ? FontAwesomeIcons.arrowRight
                              : FontAwesomeIcons.arrowLeft,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: KokeSpace.xs),
                      Expanded(
                        child: Text('Remote', style: type.headlineMedium),
                      ),
                      if (!stackedHeader) status,
                    ],
                  ),
                  if (stackedHeader)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: status,
                    ),
                  const SizedBox(height: KokeSpace.xxl),
                  if (current) ...[
                    KokeStateTransition(
                      stateKey: playback.playbackId ?? 'current-song',
                      child: Column(
                        key: const Key('remote_now_playing'),
                        children: [
                          Text(
                            'NOW PLAYING',
                            style: type.labelMedium?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                          const SizedBox(height: KokeSpace.sm),
                          Text(
                            playback.title!,
                            textAlign: TextAlign.center,
                            style: type.titleLarge,
                          ),
                          if (artist.isNotEmpty) ...[
                            const SizedBox(height: KokeSpace.xs),
                            Text(
                              artist,
                              textAlign: TextAlign.center,
                              style: secondary,
                            ),
                          ],
                          if (singer.isNotEmpty) ...[
                            const SizedBox(height: KokeSpace.xs),
                            Text(
                              'Singing: $singer',
                              textAlign: TextAlign.center,
                              style: type.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ],
                          const SizedBox(height: KokeSpace.sm),
                          KokeStateTransition(
                            stateKey: playback.status,
                            child: Text(
                              _status(playback.status),
                              style: type.bodySmall?.copyWith(
                                color: playback.status == 'error'
                                    ? colors.errorText
                                    : colors.cyan,
                              ),
                            ),
                          ),
                          if (const {
                            'loading',
                            'buffering',
                            'requested_play',
                          }.contains(playback.status))
                            Padding(
                              padding: const EdgeInsets.only(top: KokeSpace.xs),
                              child: SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(
                                  value: KokeMotion.reduced(context)
                                      ? 0.5
                                      : null,
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: KokeSpace.xl),
                    Column(
                      key: const Key('remote_progress'),
                      children: [
                        TweenAnimationBuilder<double>(
                          duration: KokeMotion.duration(
                            context,
                            KokeMotion.standard,
                          ),
                          tween: Tween(begin: 0, end: progress),
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                                value: value,
                                minHeight: 6,
                                color: colors.cyan,
                                backgroundColor: colors.surfaceAlt,
                                borderRadius: BorderRadius.circular(6),
                              ),
                        ),
                        const SizedBox(height: KokeSpace.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                remoteTime(playback.positionMs),
                                style: type.bodySmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ),
                            Flexible(
                              child: Text(
                                remoteTime(playback.durationMs),
                                style: type.bodySmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ] else if (authoritative) ...[
                    Text(
                      'Nothing is playing',
                      textAlign: TextAlign.center,
                      style: type.titleLarge,
                    ),
                    const SizedBox(height: KokeSpace.sm),
                    Text(
                      canAdvance
                          ? 'Play the next song from the queue.'
                          : 'Open the queue to see upcoming songs.',
                      textAlign: TextAlign.center,
                      style: secondary,
                    ),
                  ],
                  if (connectionMessage != null) ...[
                    if (authoritative) const SizedBox(height: KokeSpace.xl),
                    connectionPrompt(context, connectionMessage),
                  ],
                  if (current || (authoritative && canAdvance)) ...[
                    const SizedBox(height: KokeSpace.xxl),
                    Row(
                      key: const Key('remote_primary_controls'),
                      children: [
                        Expanded(
                          child: _action(
                            context: context,
                            key: const Key('remote_replay'),
                            icon: FontAwesomeIcons.arrowRotateLeft,
                            label: 'Restart',
                            enabled: session.canWrite && current && !busy,
                            onTap: () => send(session.replay),
                          ),
                        ),
                        const SizedBox(width: KokeSpace.sm),
                        Expanded(
                          child: Center(
                            child: SizedBox.square(
                              dimension: 80,
                              child: KokePressScale(
                                enabled: canPlayPause,
                                child: FilledButton(
                                  key: const Key('remote_play_pause'),
                                  onPressed: canPlayPause
                                      ? () => send(
                                          playing
                                              ? session.pause
                                              : session.play,
                                        )
                                      : null,
                                  style: FilledButton.styleFrom(
                                    shape: const CircleBorder(),
                                    backgroundColor: colors.cyan,
                                    foregroundColor: colors.onAccent,
                                    padding: EdgeInsets.zero,
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: KokeMotion.duration(
                                      context,
                                      KokeMotion.fast,
                                    ),
                                    child: FaIcon(
                                      key: ValueKey(playing),
                                      playing
                                          ? FontAwesomeIcons.pause
                                          : FontAwesomeIcons.play,
                                      size: 34,
                                      semanticLabel: playing ? 'Pause' : 'Play',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: KokeSpace.sm),
                        Expanded(
                          child: _action(
                            context: context,
                            key: const Key('remote_next'),
                            icon: FontAwesomeIcons.forwardStep,
                            label: 'Next',
                            enabled: canAdvance && !busy,
                            onTap: () => send(session.next),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (current) ...[
                    const SizedBox(height: KokeSpace.lg),
                    Row(
                      key: const Key('remote_secondary_controls'),
                      children: [
                        Expanded(
                          child: _action(
                            context: context,
                            key: const Key('remote_seek_back'),
                            icon: FontAwesomeIcons.backward,
                            label: '-10 sec',
                            enabled: canSeek && !busy,
                            onTap: () => send(() => session.seek(-10000)),
                          ),
                        ),
                        const SizedBox(width: KokeSpace.sm),
                        Expanded(
                          child: _action(
                            context: context,
                            key: const Key('remote_stop'),
                            icon: FontAwesomeIcons.stop,
                            label: 'Stop',
                            stopStyle: true,
                            enabled: session.canWrite && current && !busy,
                            onTap: () => send(session.stop),
                          ),
                        ),
                        const SizedBox(width: KokeSpace.sm),
                        Expanded(
                          child: _action(
                            context: context,
                            key: const Key('remote_seek_forward'),
                            icon: FontAwesomeIcons.forward,
                            label: '+10 sec',
                            enabled: canSeek && !busy,
                            onTap: () => send(() => session.seek(10000)),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: KokeSpace.xxl),
                  KokePressScale(
                    child: OutlinedButton.icon(
                      key: const Key('remote_open_queue'),
                      onPressed: widget.onOpenQueue,
                      icon: FaIcon(FontAwesomeIcons.listUl, size: 20),
                      label: AnimatedSwitcher(
                        duration: KokeMotion.duration(context, KokeMotion.fast),
                        child: Text(
                          'Open Queue ($queueCount)',
                          key: ValueKey(queueCount),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        foregroundColor: colors.cyan,
                        side: BorderSide(color: colors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(KokeSpace.lg),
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
    this.onOpenSearch,
    this.onOpenSongbook,
    this.onOpenConnection,
    this.openRepository,
    this.durationLookup,
    this.durationCache,
  });

  final SharedSessionConnection session;
  final RemoteCommand onCommand;
  final VoidCallback onClose;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenSongbook;
  final VoidCallback? onOpenConnection;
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

  Widget _readyToSing(BuildContext context) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    return Align(
      alignment: const Alignment(0, -.28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(FontAwesomeIcons.listUl, size: 52, color: colors.cyan),
          const SizedBox(height: KokeSpace.xxl),
          Text(
            'Ready to sing?',
            textAlign: TextAlign.center,
            style: type.headlineSmall,
          ),
          const SizedBox(height: KokeSpace.sm),
          Text(
            'Add your first song to the queue.',
            textAlign: TextAlign.center,
            style: type.bodyMedium?.copyWith(color: colors.muted),
          ),
          if (widget.onOpenSearch != null) ...[
            const SizedBox(height: KokeSpace.xxl),
            FilledButton.icon(
              icon: const FaIcon(FontAwesomeIcons.magnifyingGlass, size: 20),
              label: const Text('Search songs', textAlign: TextAlign.center),
              style: KokeButtons.primary(colors),
              onPressed: widget.onOpenSearch,
            ),
          ],
          if (widget.onOpenSongbook != null) ...[
            const SizedBox(height: KokeSpace.md),
            TextButton(
              onPressed: widget.onOpenSongbook,
              style: KokeButtons.text(colors),
              child: const Text('Open Songbook', textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.session,
    builder: (context, _) {
      final session = widget.session;
      final playback = session.playback;
      final noUpcoming = session.upcoming.isEmpty;
      final readyToSing =
          session.hasAuthoritativeSnapshot &&
          session.state == 'joined' &&
          playback.title == null &&
          playback.playbackId == null &&
          playback.status == 'idle' &&
          noUpcoming;
      final currentDisplay = playback.title == null
          ? null
          : songDisplay(
              playback.title!,
              artist: playback.artist,
              channel: playback.channel,
            );
      final stackedHeader = MediaQuery.textScalerOf(context).scale(16) >= 32;
      final currentArtist = currentDisplay?.artist ?? '';
      final awaitingSnapshot =
          session.credential != null &&
          !session.hasAuthoritativeSnapshot &&
          playback.title == null &&
          session.upcoming.isEmpty &&
          (session.state != 'joined' || session.error == null) &&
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
                    padding: const EdgeInsets.fromLTRB(
                      KokeSpace.xl, KokeSpace.sm, KokeSpace.xl, 0,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: widget.onClose,
                          icon: FaIcon(
                            Directionality.of(context) == TextDirection.rtl
                                ? FontAwesomeIcons.arrowRight
                                : FontAwesomeIcons.arrowLeft,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: KokeSpace.xs),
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
                      padding: EdgeInsets.fromLTRB(
                        readyToSing ? KokeSpace.xxl : 18,
                        KokeSpace.md,
                        readyToSing ? KokeSpace.xxl : 18,
                        18,
                      ),
                      child: CustomScrollView(
                        slivers: readyToSing
                            ? [
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: _readyToSing(context),
                                ),
                              ]
                            : [
                          SliverToBoxAdapter(
                            child: SizedBox(
                              width: double.infinity,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (session.hasAuthoritativeSnapshot || playback.title != null) ...[
                                    KokeStateTransition(
                                      stateKey:
                                          playback.playbackId ??
                                          'no-current-song',
                                      child: Container(
                                        padding: const EdgeInsets.all(KokeSpace.lg),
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
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            FaIcon(
                                              FontAwesomeIcons.music,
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
                                                  if (currentDisplay != null)
                                                    Text(
                                                      currentDisplay.title,
                                                      semanticsLabel: playback.title,
                                                      maxLines: currentArtist.isEmpty ? 2 : 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: Theme.of(context).textTheme.titleMedium,
                                                    )
                                                  else
                                                    const SongRowText.title(
                                                      'Nothing is playing',
                                                      muted: true,
                                                    ),
                                                  if (currentArtist.isNotEmpty) ...[
                                                    const SizedBox(height: KokeSpace.xs),
                                                    Text(
                                                      currentArtist,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: Theme.of(context).textTheme.bodySmall,
                                                    ),
                                                  ],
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
                                    const SizedBox(height: KokeSpace.lg),
                                  ],
                                  if (session.hasAuthoritativeSnapshot || awaitingSnapshot || session.upcoming.isNotEmpty) ...[
                                    Padding(
                                      key: const Key('queue_up_next_header'),
                                      padding: const EdgeInsets.symmetric(horizontal: KokeSpace.md),
                                      child: Builder(
                                        builder: (context) {
                                          final count = session.upcoming.length;
                                          final heading = Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'Up Next',
                                                  maxLines: stackedHeader ? null : 1,
                                                  overflow: stackedHeader
                                                      ? null
                                                      : TextOverflow.ellipsis,
                                                  style: Theme.of(context).textTheme.titleLarge,
                                                ),
                                              ),
                                              if (count > 0) ...[
                                                const SizedBox(width: KokeSpace.sm),
                                                AnimatedSwitcher(
                                                  key: const Key('queue_count_badge'),
                                                  duration: KokeMotion.duration(context, KokeMotion.fast),
                                                  child: Container(
                                                    key: ValueKey(count),
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: KokeColors.of(context).surfaceAlt,
                                                      borderRadius: BorderRadius.circular(9),
                                                    ),
                                                    child: Text(
                                                      '$count',
                                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                        color: KokeColors.of(context).cyan,
                                                        fontWeight: KokeType.numericWeight,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          );
                                          if (count == 0) return heading;
                                          final clearAll = SizedBox(
                                            width: stackedHeader ? null : 104,
                                            child: TextButton(
                                              key: const Key('queue_clear_all'),
                                              onPressed: session.canWrite && !busy ? clear : null,
                                              style: KokeButtons.destructive(context).copyWith(
                                                alignment: AlignmentDirectional.centerEnd,
                                                padding: const WidgetStatePropertyAll(
                                                  EdgeInsetsDirectional.only(start: KokeSpace.xs),
                                                ),
                                              ),
                                              child: const Text('Clear all', textAlign: TextAlign.end),
                                            ),
                                          );
                                          return stackedHeader
                                              ? Column(
                                                  crossAxisAlignment: CrossAxisAlignment.end,
                                                  children: [heading, clearAll],
                                                )
                                              : Row(
                                                  children: [
                                                    Expanded(child: heading),
                                                    const SizedBox(width: KokeSpace.sm),
                                                    clearAll,
                                                  ],
                                                );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  if (awaitingSnapshot)
                                    const KokeSkeletonRows(
                                      count: 3,
                                      kind: KokeSkeletonKind.queue,
                                    )
                                  else if (!session.hasAuthoritativeSnapshot) ...[
                                    KokeContentState(
                                      icon: session.state == 'joined'
                                          ? FontAwesomeIcons.triangleExclamation
                                          : FontAwesomeIcons.plugCircleXmark,
                                      title: session.state != 'joined'
                                          ? 'TV not connected'
                                          : session.error == null
                                          ? 'Syncing with TV…'
                                          : 'Queue couldn’t sync',
                                      description: session.upcoming.isEmpty
                                          ? 'Open Connection to see the shared queue.'
                                          : 'Showing the last queue received from your TV.',
                                    ),
                                    if (session.state != 'joined' && widget.onOpenConnection != null)
                                      Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: TextButton(
                                          onPressed: widget.onOpenConnection,
                                          child: const Text('Open Connection'),
                                        ),
                                      ),
                                  ] else if (noUpcoming)
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      spacing: KokeSpace.sm,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: KokeSpace.sm),
                                          child: Text(
                                            'No upcoming songs',
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                              color: KokeColors.of(context).muted,
                                            ),
                                          ),
                                        ),
                                        if (widget.onOpenSearch != null)
                                          TextButton(
                                            onPressed: widget.onOpenSearch,
                                            child: const Text('Search songs'),
                                          ),
                                      ],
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
                              final owner = item.addedByName.trim();
                              final addedBy = owner.isNotEmpty
                                  ? owner
                                  : item.singerName.trim();
                              final display = queueCardDisplay(
                                item,
                                catalogMatch:
                                    _catalogMatches[(item.title, item.channel)],
                              );
                              return Container(
                                key: Key('queue_item_${item.id}'),
                                margin: const EdgeInsets.only(bottom: KokeSpace.md),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: KokeSpace.lg,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: KokeColors.of(context).surface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: SongCardLayout(
                                  leading: Container(
                                    key: Key('queue_number_${item.id}'),
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: KokeColors.of(context)
                                          .surfaceAlt,
                                      borderRadius: BorderRadius.circular(KokeSpace.sm),
                                    ),
                                    child: Text(
                                      '${index + 1}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: KokeType.numericWeight,
                                            color: KokeColors.of(context)
                                                .highlight,
                                          ),
                                    ),
                                  ),
                                  details: Column(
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
                                              semanticsLabel: item.title,
                                              maxLines: display.metadata.isEmpty ? 2 : 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context).textTheme.titleSmall,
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
                                        const SizedBox(height: KokeSpace.xs),
                                        Text(
                                          display.metadata,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ],
                                      if (!own && addedBy.isNotEmpty) ...[
                                        const SizedBox(height: KokeSpace.xs),
                                        Text(
                                          'Added by $addedBy',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ],
                                    ],
                                  ),
                                  actions: SizedBox(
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
                                                child: FaIcon(
                                                  FontAwesomeIcons.gripLines,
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
                                            style: KokeButtons.destructive(context),
                                            icon: const FaIcon(
                                              FontAwesomeIcons.solidTrashCan,
                                              size: 20,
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
