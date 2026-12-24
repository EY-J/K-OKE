import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'feasibility/shared_session.dart';
import 'connection_tutorial.dart';
import 'invite_singer_sheet.dart';
import 'koke_motion.dart';
import 'koke_theme.dart';

class _ConnectionStatus {
  const _ConnectionStatus(
    this.heading,
    this.message,
    this.icon, {
    this.failure = false,
    this.success = false,
    this.retryableError = false,
  });

  final String heading;
  final String message;
  final IconData icon;
  final bool failure;
  final bool success;
  final bool retryableError;

  static _ConnectionStatus from(SharedSessionConnection session) {
    if (session.state == 'session ended' ||
        session.state == 'pairing expired') {
      return const _ConnectionStatus(
        'TV session unavailable',
        'Unpair before joining another TV session.',
        Icons.link_off_rounded,
      );
    }
    if (session.state == 'pairing recovery required') {
      return const _ConnectionStatus(
        'Saved pairing needs attention',
        unreadableTvPairingMessage,
        Icons.verified_user_outlined,
        failure: true,
      );
    }
    if (session.state == 'joined') {
      return const _ConnectionStatus(
        'Connected',
        'Successfully connected to your TV.',
        Icons.check_circle_outline_rounded,
        success: true,
      );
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
        Icons.verified_user_outlined,
        failure: true,
      );
    }
    if (error.contains('incorrect pin') || error.contains('wrong pin')) {
      return const _ConnectionStatus(
        'Incorrect PIN',
        'Incorrect PIN. Please try again.',
        Icons.lock_outline_rounded,
        failure: true,
      );
    }
    if (error.contains('enter the six-digit pin')) {
      return const _ConnectionStatus(
        'Check the PIN',
        'Enter the six-digit PIN shown on your TV.',
        Icons.lock_outline_rounded,
        failure: true,
      );
    }
    if (error.contains('invalid_or_expired_invitation') ||
        error.contains('invalid or expired shared-session qr')) {
      return const _ConnectionStatus(
        'Unable to join',
        'Check the TV PIN, or scan a new QR code from your TV.',
        Icons.qr_code_rounded,
        failure: true,
      );
    }
    if (error.contains('expired')) {
      return const _ConnectionStatus(
        'QR code expired',
        'Scan a new QR code from your TV.',
        Icons.qr_code_rounded,
        failure: true,
      );
    }
    if (error.isNotEmpty) {
      return const _ConnectionStatus(
        'Unable to connect',
        'Please try again.',
        Icons.wifi_off_rounded,
        failure: true,
        retryableError: true,
      );
    }
    if (session.state == 'joining') {
      return const _ConnectionStatus(
        'Connecting to your TV...',
        'Keep your TV turned on and connected to Wi-Fi.',
        Icons.sync_rounded,
      );
    }
    if (session.state == 'reconnecting') {
      return const _ConnectionStatus(
        'Reconnecting to your TV...',
        'Keep your TV turned on and connected to Wi-Fi.',
        Icons.sync_rounded,
      );
    }
    if (session.state == 'session ended') {
      return const _ConnectionStatus(
        'TV session ended',
        'Scan a new QR code from your TV.',
        Icons.tv_off_rounded,
      );
    }
    if (session.credential != null) {
      return const _ConnectionStatus(
        'TV not connected',
        'Open the TV session to reconnect.',
        Icons.tv_off_rounded,
      );
    }
    return const _ConnectionStatus(
      'Not paired',
      'Connect to your TV to get started.',
      Icons.tv_rounded,
    );
  }
}

/// Presents the existing V2 join actions without owning pairing or socket state.
class ConnectionModal extends StatelessWidget {
  const ConnectionModal({
    super.key,
    required this.session,
    required this.onScanQr,
    required this.onPasteQr,
    required this.onReconnect,
    this.onEditNickname,
    required this.onLeave,
    required this.onClose,
  });

  final SharedSessionConnection session;
  final VoidCallback onScanQr;
  final VoidCallback onPasteQr;
  final VoidCallback onReconnect;
  final VoidCallback? onEditNickname;
  final VoidCallback onLeave;
  final VoidCallback onClose;

  String _initials(String nickname) {
    final words = nickname
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return String.fromCharCodes(words.first.runes.take(2)).toUpperCase();
    }
    return words
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
  }

  Widget _profileRow(BuildContext context, String? nickname) {
    final colors = KokeColors.of(context);
    final name = nickname?.trim();
    return Row(
      key: const Key('connection_singer_profile_card'),
      children: [
        Container(
          key: const Key('connection_singer_avatar'),
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            shape: BoxShape.circle,
          ),
          child: Text(
            _initials(name ?? ''),
            style: TextStyle(color: colors.cyan, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'YOUR SINGER NICKNAME',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 2),
              Text(
                name == null || name.isEmpty ? 'Choose nickname' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          key: const Key('connection_edit_nickname'),
          onPressed: onEditNickname,
          icon: const Icon(Icons.edit_rounded, size: 16),
          label: const Text('Edit'),
          style: TextButton.styleFrom(
            foregroundColor: colors.cyan,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
        ),
      ],
    );
  }

  ButtonStyle _connectionActionStyle(BuildContext context) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
    visualDensity: VisualDensity.compact,
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
    textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );

  Widget _scanButton(BuildContext context, {required bool outlined}) {
    const icon = Icon(Icons.qr_code_scanner_rounded, size: 16);
    const label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('Scan TV QR', maxLines: 1, softWrap: false),
    );
    final colors = KokeColors.of(context);
    final style = KokeButtonFeedback.style(
      _connectionActionStyle(context).merge(
        OutlinedButton.styleFrom(
          foregroundColor: colors.cyan,
          backgroundColor: colors.navigationTile,
          disabledBackgroundColor: colors.surface,
          disabledForegroundColor: colors.muted,
          side: outlined ? BorderSide(color: colors.border) : null,
        ),
      ),
      colors.cyan,
    );
    return SizedBox(
      height: 48,
      child: outlined
          ? OutlinedButton.icon(
              onPressed: onScanQr,
              icon: icon,
              label: label,
              style: style,
            )
          : FilledButton.icon(
              onPressed: onScanQr,
              icon: icon,
              label: label,
              style: style,
            ),
    );
  }

  Widget _leaveButton(BuildContext context, bool hasPairing) {
    final colors = KokeColors.of(context);
    final mutedRed = Color.lerp(colors.errorText, colors.muted, .12)!;
    final borderRed = Color.lerp(colors.border, mutedRed, .55)!;
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: hasPairing ? onLeave : null,
        icon: const Icon(Icons.link_off_rounded, size: 16),
        label: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Unpair', maxLines: 1, softWrap: false),
        ),
        style: KokeButtonFeedback.style(
          _connectionActionStyle(context)
              .merge(
                OutlinedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: mutedRed,
                  disabledForegroundColor: colors.muted,
                ),
              )
              .copyWith(
                side: WidgetStateProperty.resolveWith(
                  (states) => BorderSide(
                    color: states.contains(WidgetState.disabled)
                        ? colors.border
                        : borderRed,
                  ),
                ),
              ),
          mutedRed,
        ),
      ),
    );
  }

  Widget _statusCard(BuildContext context, _ConnectionStatus status) {
    final colors = KokeColors.of(context);
    final accent = status.failure
        ? colors.errorText
        : status.success
        ? colors.connected
        : colors.cyan;
    return Container(
      key: const Key('connection_status_card'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(status.icon, color: accent, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.heading,
                      style: TextStyle(
                        color: colors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status.message,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (session.state == 'joining' ||
                  session.isReconnectionAttemptActive) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.cyan,
                      ),
                    ),
                  ),
                ),
              ] else if (status.retryableError &&
                  session.canRetrySavedPairing) ...[
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('connection_reconnect_icon'),
                  tooltip: 'Reconnect to TV',
                  onPressed: onReconnect,
                  icon: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: colors.cyan,
                    ),
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ],
          ),
          if (status.success && onEditNickname != null) ...[
            const SizedBox(height: 11),
            Divider(height: 1, thickness: 1, color: colors.border),
            const SizedBox(height: 10),
            _profileRow(context, session.nickname),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: session,
    builder: (context, _) {
      final joined = session.state == 'joined';
      final hasPairing = session.hasSavedPairing;
      final status = _ConnectionStatus.from(session);
      return Scaffold(
        backgroundColor: KokeColors.of(context).background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Close connection',
                        onPressed: onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Connection',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ConnectionTutorial(joined: joined),
                  KokeStateTransition(
                    stateKey: '${status.heading}:${status.message}',
                    child: _statusCard(context, status),
                  ),
                  if (session.joinNotice case final notice?) ...[
                    const SizedBox(height: 8),
                    Text(
                      notice,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: KokeColors.of(context).errorText),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (session.canInvite) ...[
                    FilledButton.icon(
                      key: const Key('invite_a_singer'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        showDragHandle: true,
                        builder: (_) => InviteSingerSheet(session: session),
                      ),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Invite a Singer'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    key: const Key('connection_actions'),
                    children: [
                      Expanded(child: _scanButton(context, outlined: joined)),
                      const SizedBox(width: 10),
                      Expanded(child: _leaveButton(context, hasPairing)),
                    ],
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.center,
                      child: TextButton.icon(
                        onPressed: joined ? null : onPasteQr,
                        icon: const Icon(Icons.content_paste_rounded, size: 16),
                        label: const Text('Paste Invitation JSON'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          textStyle: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
