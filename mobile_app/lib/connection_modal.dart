import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'feasibility/shared_session.dart';
import 'connection_tutorial.dart';
import 'invite_singer_sheet.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

/// The connection state displayed by Home and Connection.
enum ConnectionPhase {
  connected('Connected'),
  connecting('Connecting'),
  reconnecting('Reconnecting'),
  pairedOffline('Paired but offline'),
  notPaired('Not paired');

  const ConnectionPhase(this.label);
  final String label;

  String get homeLabel => switch (this) {
    notPaired => 'Connect to TV',
    pairedOffline => 'Paired offline',
    _ => label,
  };

  static ConnectionPhase from(SharedSessionConnection session) {
    if (session.state == 'joined') return connected;
    if (session.state == 'joining') return connecting;
    if ((session.state == 'reconnecting' ||
            session.isReconnectionAttemptActive) &&
        (session.error?.isEmpty ?? true)) {
      return reconnecting;
    }
    return session.hasSavedPairing ? pairedOffline : notPaired;
  }
}

class _ConnectionStatus {
  const _ConnectionStatus(
    this.heading,
    this.message, {
    this.failure = false,
    this.success = false,
    this.retryableError = false,
  });

  final String heading;
  final String? message;
  final bool failure;
  final bool success;
  final bool retryableError;

  static _ConnectionStatus from(
    SharedSessionConnection session,
    ConnectionPhase phase,
  ) {
    if (session.state == 'session ended' ||
        session.state == 'pairing expired') {
      return const _ConnectionStatus(
        'TV session unavailable',
        'Unpair before joining another TV session.',
      );
    }
    if (session.state == 'pairing recovery required') {
      return const _ConnectionStatus(
        'Saved pairing needs attention',
        unreadableTvPairingMessage,
        failure: true,
      );
    }
    if (session.state == 'joined') {
      return const _ConnectionStatus('Connected', null, success: true);
    }
    final error = session.error?.toLowerCase() ?? '';
    if (error.contains('certificate') ||
        error.contains('identity') ||
        error.contains('credential') ||
        session.state == 'secure re-pair required' ||
        session.state == 'rejected' && error.contains('unauthorized')) {
      return const _ConnectionStatus(
        'Secure connection needs attention',
        'Scan a new TV QR to reconnect securely.',
        failure: true,
      );
    }
    if (error.contains('incorrect pin') || error.contains('wrong pin')) {
      return const _ConnectionStatus(
        'Incorrect PIN',
        'Use the Shared PIN shown on your TV.',
        failure: true,
      );
    }
    if (error.contains('enter the six-digit pin')) {
      return const _ConnectionStatus(
        'Check the PIN',
        'Enter the six-digit PIN shown on your TV.',
        failure: true,
      );
    }
    if (error.contains('invalid_or_expired_invitation') ||
        error.contains('invalid or expired shared-session qr')) {
      return const _ConnectionStatus(
        'Unable to join',
        'Check the TV PIN, or scan a new QR code from your TV.',
        failure: true,
      );
    }
    if (error.contains('expired')) {
      return const _ConnectionStatus(
        'QR code expired',
        'Scan a new QR code from your TV.',
        failure: true,
      );
    }
    if (error.isNotEmpty) {
      return _ConnectionStatus(
        phase == ConnectionPhase.pairedOffline
            ? phase.label
            : 'Unable to connect',
        'Check that your TV is on and on the same Wi-Fi.',
        failure: true,
        retryableError: true,
      );
    }
    return switch (phase) {
      ConnectionPhase.connecting ||
      ConnectionPhase.reconnecting => _ConnectionStatus(
        phase.label,
        'Keep your TV on and connected to Wi-Fi.',
      ),
      ConnectionPhase.pairedOffline => _ConnectionStatus(
        phase.label,
        'Open K-OKE on your TV to reconnect.',
      ),
      _ => _ConnectionStatus(phase.label, null),
    };
  }
}

/// Presents the existing V2 join actions without owning pairing or socket state.
class ConnectionModal extends StatelessWidget {
  const ConnectionModal({
    super.key,
    required this.session,
    required this.onScanQr,
    required this.onReconnect,
    this.onEditNickname,
    required this.onLeave,
    required this.onClose,
  });

  final SharedSessionConnection session;
  final VoidCallback onScanQr;
  final VoidCallback onReconnect;
  final VoidCallback? onEditNickname;
  final VoidCallback onLeave;
  final VoidCallback onClose;

  Widget _profileRow(BuildContext context, String? nickname) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final name = nickname?.trim();
    return Column(
      key: const Key('connection_singer_profile_card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Singer nickname',
          style: type.bodySmall?.copyWith(color: colors.muted),
        ),
        const SizedBox(height: KokeSpace.sm),
        DecoratedBox(
          key: const Key('connection_nickname_row'),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(KokeSpace.md),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KokeSpace.lg,
              vertical: KokeSpace.xs,
            ),
            child: Row(
              children: [
                FaIcon(
                  FontAwesomeIcons.microphone,
                  size: 20,
                  color: colors.cyan,
                ),
                const SizedBox(width: KokeSpace.md),
                Expanded(
                  child: Text(
                    name == null || name.isEmpty ? 'Choose nickname' : name,
                    style: type.titleMedium?.copyWith(color: colors.text),
                  ),
                ),
                if (onEditNickname != null)
                  TextButton.icon(
                    key: const Key('connection_edit_nickname'),
                    onPressed: onEditNickname,
                    icon: const FaIcon(FontAwesomeIcons.pen, size: 16),
                    label: const Text('Edit'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _scanButton(
    BuildContext context, {
    required bool outlined,
    required bool primary,
  }) {
    const icon = FaIcon(FontAwesomeIcons.qrcode, size: 22);
    const label = Text('Scan TV QR', textAlign: TextAlign.center);
    final style = primary
        ? FilledButtonTheme.of(context).style ??
              KokeButtons.primary(KokeColors.of(context))
        : KokeButtons.secondary(context, outlined: outlined);
    final compact = style.copyWith(
      padding: const WidgetStatePropertyAll(EdgeInsets.all(KokeSpace.sm)),
    );
    return outlined
        ? OutlinedButton.icon(
            onPressed: onScanQr,
            icon: icon,
            label: label,
            style: compact,
          )
        : FilledButton.icon(
            onPressed: onScanQr,
            icon: icon,
            label: label,
            style: compact,
          );
  }

  Widget _leaveButton(BuildContext context, bool hasPairing) =>
      OutlinedButton.icon(
        onPressed: hasPairing ? () => _confirmUnpair(context) : null,
        icon: const FaIcon(FontAwesomeIcons.linkSlash, size: 20),
        label: const Text('Unpair', textAlign: TextAlign.center),
        style: KokeButtons.destructiveOutline(context).copyWith(
          padding: const WidgetStatePropertyAll(EdgeInsets.all(KokeSpace.sm)),
        ),
      );

  Future<void> _confirmUnpair(BuildContext context) async {
    final saved = session.credential;
    final connected = session.state == 'joined';
    final confirmed = await showKokeDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Unpair this phone?'),
        content: Text(
          connected
              ? 'This disconnects this phone. To join again, scan the QR code on your TV.'
              : 'This removes the saved pairing from this phone. The TV may still list this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: KokeButtons.destructiveFilled(dialog),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        context.mounted &&
        session.hasSavedPairing &&
        saved?.tvId == session.credential?.tvId &&
        saved?.sessionId == session.credential?.sessionId) {
      onLeave();
    }
  }

  Widget _header(BuildContext context, ConnectionPhase phase) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final accent = switch (phase) {
      ConnectionPhase.connected => colors.connected,
      ConnectionPhase.connecting || ConnectionPhase.reconnecting =>
        KokeNotice.accent(KokeNoticeTone.warning, colors: colors),
      ConnectionPhase.pairedOffline => colors.errorText,
      ConnectionPhase.notPaired => colors.muted,
    };
    return Row(
      key: const Key('connection_header'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KokeSpace.sm),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KokeSpace.md,
              runSpacing: KokeSpace.xs,
              children: [
                Text('Connection', style: type.headlineMedium),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: FaIcon(
                          FontAwesomeIcons.solidCircle,
                          key: const Key('connection_status_dot'),
                          size: 8,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: KokeSpace.xs),
                      Flexible(
                        child: Text(
                          phase.label,
                          style: type.labelLarge?.copyWith(
                            color: phase == ConnectionPhase.notPaired
                                ? colors.muted
                                : colors.text,
                            fontWeight: FontWeight.w500,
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
        const SizedBox(width: KokeSpace.xs),
        IconButton(
          tooltip: 'Close connection',
          onPressed: onClose,
          constraints: const BoxConstraints.tightFor(
            width: KokeButtons.target,
            height: KokeButtons.target,
          ),
          icon: const FaIcon(FontAwesomeIcons.xmark, size: 20),
        ),
      ],
    );
  }

  Widget? _connectionDetails(
    BuildContext context,
    ConnectionPhase phase,
    _ConnectionStatus status,
  ) {
    final colors = KokeColors.of(context);
    final type = Theme.of(context).textTheme;
    final issue = status.heading == phase.label ? null : status.heading;
    final message = status.message;
    final busy =
        !status.failure &&
        (session.state == 'joining' || session.isReconnectionAttemptActive);
    final retry =
        !busy && status.retryableError && session.canRetrySavedPairing;
    final profile =
        status.success && (session.nickname != null || onEditNickname != null);
    final hasDetails = issue != null || message != null || retry;
    if (!hasDetails && !profile) return null;

    return Column(
      key: const Key('connection_details'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasDetails)
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: issue != null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (issue != null) Text(issue, style: type.titleMedium),
                      if (message != null)
                        Padding(
                          padding: EdgeInsets.only(
                            top: issue != null ? KokeSpace.xs : 0,
                          ),
                          child: Text(
                            message,
                            style: type.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (retry)
                IconButton(
                  key: const Key('connection_reconnect_icon'),
                  tooltip: 'Reconnect to TV',
                  onPressed: onReconnect,
                  icon: FaIcon(
                    FontAwesomeIcons.arrowRotateRight,
                    color: colors.cyan,
                  ),
                ),
            ],
          ),
        if (profile) ...[
          if (hasDetails) const SizedBox(height: KokeSpace.lg),
          _profileRow(context, session.nickname),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: session,
    builder: (context, _) {
      final phase = ConnectionPhase.from(session);
      final joined = phase == ConnectionPhase.connected;
      final hasPairing = session.hasSavedPairing;
      final status = _ConnectionStatus.from(session, phase);
      final showTutorial =
          phase == ConnectionPhase.notPaired && !status.failure;
      final details = _connectionDetails(context, phase, status);
      final colors = KokeColors.of(context);
      return SafeArea(
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: KokeSpace.lg,
            vertical: KokeSpace.md,
          ),
          constraints: const BoxConstraints(maxWidth: 640),
          backgroundColor: colors.background,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KokeSpace.xl),
            side: BorderSide(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: double.infinity,
            child: ListView(
              primary: false,
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                KokeSpace.xl,
                KokeSpace.md,
                KokeSpace.xl,
                KokeSpace.xxl + KokeSpace.sm,
              ),
              children: [
                _header(context, phase),
                if (showTutorial) ...[
                  const SizedBox(height: KokeSpace.xl),
                  const ConnectionTutorial(joined: false),
                  const SizedBox(height: KokeSpace.md),
                  Text(
                    'Scan the QR code shown on your TV to connect.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: KokeColors.of(context).muted),
                  ),
                ],
                if (details != null) ...[
                  const SizedBox(height: KokeSpace.lg),
                  details,
                ],
                if (session.joinNotice case final notice?) ...[
                  const SizedBox(height: KokeSpace.sm),
                  Text(
                    notice,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: KokeColors.of(context).errorText),
                  ),
                ],
                const SizedBox(height: KokeSpace.xl),
                if (session.canInvite) ...[
                  FilledButton.icon(
                    key: const Key('invite_a_singer'),
                    onPressed: () => showKokeBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => InviteSingerSheet(session: session),
                    ),
                    icon: const FaIcon(FontAwesomeIcons.userPlus, size: 20),
                    label: const Text('Invite a Singer'),
                  ),
                  const SizedBox(height: KokeSpace.md),
                ],
                if (hasPairing || joined)
                  IntrinsicHeight(
                    child: Row(
                      key: const Key('connection_actions'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _scanButton(
                            context,
                            outlined: joined,
                            primary: false,
                          ),
                        ),
                        const SizedBox(width: KokeSpace.md),
                        Expanded(child: _leaveButton(context, hasPairing)),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    key: const Key('connection_actions'),
                    width: double.infinity,
                    child: _scanButton(context, outlined: false, primary: true),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
