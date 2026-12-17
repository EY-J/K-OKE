import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_theme.dart';

const legalPolicyVersion = '2026-12-17';
const youtubeTermsUrl = 'https://www.youtube.com/t/terms';
const googlePrivacyUrl = 'https://www.google.com/policies/privacy';
const legalContactEmail = 'ajleal27@gmail.com';
const legalContactUrl = 'mailto:$legalContactEmail';

abstract class LegalConsentStore {
  Future<String?> readVersion();
  Future<void> acceptVersion(String version);
}

class AndroidLegalConsentStore implements LegalConsentStore {
  static const channel = MethodChannel('com.koke.mobile/legal');

  @override
  Future<String?> readVersion() => channel.invokeMethod<String>('readVersion');

  @override
  Future<void> acceptVersion(String version) =>
      channel.invokeMethod<void>('acceptVersion', version);
}

Future<void> openLegalLink(String url) async {
  if (url != youtubeTermsUrl &&
      url != googlePrivacyUrl &&
      url != legalContactUrl) {
    throw const FormatException('Unsupported legal link');
  }
  await AndroidLegalConsentStore.channel.invokeMethod<void>('openLink', url);
}

String readableLegalText(String markdown) => markdown
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (match) => match[1]!)
    .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
    .replaceAll('**', '');

class PrivacyLegalPage extends StatefulWidget {
  const PrivacyLegalPage({
    super.key,
    required this.consentRequired,
    this.onAccepted,
    this.onClose,
    this.onRetry,
    this.onDeleteLocal,
    this.loadError = false,
  });

  final bool consentRequired;
  final Future<void> Function()? onAccepted;
  final VoidCallback? onClose;
  final VoidCallback? onRetry;
  final Future<void> Function()? onDeleteLocal;
  final bool loadError;

  @override
  State<PrivacyLegalPage> createState() => _PrivacyLegalPageState();
}

class _PrivacyLegalPageState extends State<PrivacyLegalPage> {
  bool agreed = false;
  bool busy = false;
  bool documentsReady = false;
  bool documentsFailed = false;
  String? error;
  String document = 'privacy.md';

  @override
  void initState() {
    super.initState();
    Future.wait([
          rootBundle.loadString('assets/privacy.md'),
          rootBundle.loadString('assets/terms.md'),
        ])
        .then((_) {
          if (mounted) setState(() => documentsReady = true);
        })
        .catchError((Object _) {
          if (mounted) setState(() => documentsFailed = true);
        });
  }

  Future<void> accept() async {
    if (!agreed || !documentsReady || busy || widget.onAccepted == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onAccepted!();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Unable to save agreement. Try again.';
        });
      }
    }
  }

  Future<void> launch(String url) async {
    try {
      await openLegalLink(url);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No app can open this link on this device.');
      }
    }
  }

  Future<void> deleteLocalLibrary() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete local library?'),
        content: const Text(
          'This removes this Phone\'s Favorites and cached Recently Played entries. It does not delete the Songbook, TV member record, shared queue, or TV playback history. TV history may appear again when this Phone reconnects. Deleting K-OKE data does not delete YouTube data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete local library'),
          ),
        ],
      ),
    );
    if (confirmed != true || widget.onDeleteLocal == null) return;
    try {
      await widget.onDeleteLocal!();
      if (mounted) {
        setState(() => error = 'Local library removed. TV data remains.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Unable to delete local library. No completion is claimed.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy & Legal'),
        automaticallyImplyLeading: !widget.consentRequired,
        leading: widget.consentRequired
            ? null
            : IconButton(
                tooltip: 'Close Privacy and Legal',
                onPressed:
                    widget.onClose ?? () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close),
              ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              key: const Key('legal-page-list'),
              padding: const EdgeInsets.all(20),
              children: [
                if (!widget.consentRequired && widget.onDeleteLocal != null)
                  TextButton.icon(
                    onPressed: deleteLocalLibrary,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete local library data'),
                  ),
                if (widget.consentRequired) ...[
                  Text(
                    'Before using K-OKE',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Read and agree to the Privacy Policy and Terms of Use. You may leave without agreeing; existing data stays on this device.',
                  ),
                  const SizedBox(height: 14),
                ],
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'privacy.md',
                      label: Text('Privacy Policy'),
                    ),
                    ButtonSegment(
                      value: 'terms.md',
                      label: Text('Terms of Use'),
                    ),
                  ],
                  selected: {document},
                  onSelectionChanged: (selected) =>
                      setState(() => document = selected.first),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 260,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SingleChildScrollView(
                    child: FutureBuilder<String>(
                      future: rootBundle.loadString('assets/$document'),
                      builder: (context, snapshot) => Text(
                        snapshot.hasError
                            ? 'Policy text is unavailable on this installation.'
                            : snapshot.hasData
                            ? readableLegalText(snapshot.data!)
                            : 'Loading policy…',
                        style: TextStyle(color: colors.text, height: 1.45),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => launch(youtubeTermsUrl),
                      child: const Text('YouTube Terms of Service'),
                    ),
                    TextButton(
                      onPressed: () => launch(googlePrivacyUrl),
                      child: const Text('Google Privacy Policy'),
                    ),
                  ],
                ),
                Text(
                  'Policy version $legalPolicyVersion',
                  style: TextStyle(color: colors.muted),
                ),
                const SelectableText(
                  legalContactEmail,
                  semanticsLabel:
                      'Contact for privacy, support and deletion: $legalContactEmail',
                ),
                TextButton(
                  onPressed: () => launch(legalContactUrl),
                  child: const Text('Email K-OKE'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Data deletion: remove individual Favorites and Recently Played entries in My Library; use Connection > Unpair to remove this phone\'s pairing. TV membership, shared queue and playback history require TV-side handling. An offline TV cannot confirm deletion. Deleting K-OKE data does not delete data held by YouTube.',
                  style: TextStyle(color: colors.muted, height: 1.4),
                ),
                const SizedBox(height: 12),
                if (documentsFailed)
                  Text(
                    'Policy text is unavailable. Agreement is blocked.',
                    style: TextStyle(color: colors.error),
                  ),
                if (widget.consentRequired) ...[
                  CheckboxListTile(
                    key: const Key('legal-agreement'),
                    value: agreed,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => agreed = value ?? false),
                    title: const Text(
                      'I agree to the Privacy Policy and Terms of Use',
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (widget.loadError)
                    TextButton(
                      onPressed: widget.onRetry,
                      child: const Text('Retry loading agreement'),
                    ),
                  if (error != null)
                    Text(error!, style: TextStyle(color: colors.error)),
                  FilledButton(
                    key: const Key('legal-continue'),
                    onPressed: agreed && documentsReady && !busy
                        ? accept
                        : null,
                    child: Text(busy ? 'Saving…' : 'Agree & Continue'),
                  ),
                  TextButton(
                    onPressed: () => SystemNavigator.pop(),
                    child: const Text('Decline and exit'),
                  ),
                ] else if (error != null)
                  Text(error!, style: TextStyle(color: colors.error)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
