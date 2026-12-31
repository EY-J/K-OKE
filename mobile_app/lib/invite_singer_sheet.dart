import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'feasibility/shared_session.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

class InviteSingerSheet extends StatefulWidget {
  const InviteSingerSheet({super.key, required this.session});

  final SharedSessionConnection session;

  @override
  State<InviteSingerSheet> createState() => _InviteSingerSheetState();
}

class _InviteSingerSheetState extends State<InviteSingerSheet> {
  static const _channel = MethodChannel('com.koke.mobile/invitation');
  SingerInvitation? _invitation;
  Uint8List? _qrPng;
  String? _error;
  bool _loading = false;
  bool _sharing = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || !widget.session.canInvite) return;
    _timer?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _invitation = null;
      _qrPng = null;
    });
    try {
      final offer = await widget.session.requestSingerInvitation();
      if (!mounted || !widget.session.canShareInvitation(offer)) return;
      final png = await _channel.invokeMethod<Uint8List>('renderQr', offer.qr);
      if (!mounted || !widget.session.canShareInvitation(offer)) return;
      if (png == null || png.isEmpty) throw StateError('QR unavailable');
      setState(() {
        _invitation = offer;
        _qrPng = png;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!widget.session.canShareInvitation(offer)) timer.cancel();
        setState(() {});
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Invitation unavailable. Try again or use the TV QR.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _share(SingerInvitation offer, Uint8List png) async {
    if (_sharing || !widget.session.canShareInvitation(offer)) return;
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      await _channel.invokeMethod<void>('shareQr', png);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to share the QR image.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final colors = KokeColors.of(context);
      final offer = _invitation;
      final png = _qrPng;
      final session = widget.session;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  FaIcon(FontAwesomeIcons.userPlus, color: colors.cyan),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Invite a Singer',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: colors.text),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close invitation',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const FaIcon(FontAwesomeIcons.xmark),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!session.canInvite)
                const Text('Reconnect to the TV to request an invitation.')
              else if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (offer != null &&
                  png != null &&
                  session.canShareInvitation(offer)) ...[
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      png,
                      width: 176,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                      semanticLabel: 'Session QR code',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: KokeSpace.sm,
                  runSpacing: KokeSpace.xs,
                  children: [
                    Text(
                      'Shared PIN',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      offer.pin,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(color: colors.cyan),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Expires in ${_remaining(offer.expiresAt)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontWeight: KokeType.numericWeight,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Guests on the same Wi-Fi can scan this QR or use Upload QR Code. Share the PIN separately.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('share_singer_invitation'),
                  onPressed: _sharing
                      ? null
                      : () => unawaited(_share(offer, png)),
                  icon: KokeButtons.activityIcon(
                    context,
                    busy: _sharing,
                    icon: FontAwesomeIcons.shareNodes,
                    size: 20,
                  ),
                  label: const Text('Share Invitation'),
                ),
              ] else ...[
                if (_error == null)
                  Text(
                    offer == null
                        ? 'Invitation unavailable.'
                        : 'This invitation has expired.',
                  ),
                TextButton.icon(
                  key: const Key('renew_singer_invitation'),
                  onPressed: _load,
                  icon: const FaIcon(FontAwesomeIcons.arrowRotateRight),
                  label: Text(offer == null ? 'Try again' : 'Renew Invitation'),
                ),
              ],
              if (_error case final error?)
                Text(error, style: TextStyle(color: colors.errorText)),
            ],
          ),
        ),
      );
    },
  );

  String _remaining(DateTime expiry) {
    final ms = expiry.difference(DateTime.now()).inMilliseconds;
    final seconds = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
