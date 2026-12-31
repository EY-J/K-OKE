import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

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

/// The inactive startup surface keeps all karaoke features outside the widget
/// tree until the current agreement has been saved or read successfully.
class LegalConsentGate extends StatefulWidget {
  const LegalConsentGate({
    super.key,
    required this.onAccepted,
    required this.onRetry,
    required this.loadError,
  });

  final Future<void> Function() onAccepted;
  final Future<bool?> Function() onRetry;
  final bool loadError;

  @override
  State<LegalConsentGate> createState() => _LegalConsentGateState();
}

class _LegalConsentGateState extends State<LegalConsentGate>
    with WidgetsBindingObserver {
  bool promptOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => prompt());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) prompt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> prompt() async {
    if (!mounted || promptOpen) return;
    promptOpen = true;
    try {
      await showKokeDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PrivacyLegalPage(
          consentRequired: true,
          onAccepted: widget.onAccepted,
          onRetry: widget.onRetry,
          loadError: widget.loadError,
        ),
      );
    } finally {
      promptOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('K-OKE'),
        leading: KokeButtons.appBarLeading(context),
        toolbarHeight: KokeType.toolbarHeight(context),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Review our policies to continue.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.muted),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: prompt,
                  child: const Text('Review policies'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
  final Future<bool?> Function()? onRetry;
  final Future<void> Function()? onDeleteLocal;
  final bool loadError;

  @override
  State<PrivacyLegalPage> createState() => _PrivacyLegalPageState();
}

class _PrivacyLegalPageState extends State<PrivacyLegalPage> {
  late final Future<String> privacyContent;
  late final Future<String> termsContent;
  late bool retryNeeded = widget.loadError;
  bool agreed = false;
  bool busy = false;
  bool documentsReady = false;
  bool documentsFailed = false;
  String? error;

  @override
  void initState() {
    super.initState();
    privacyContent = rootBundle.loadString('assets/privacy.md');
    termsContent = rootBundle.loadString('assets/terms.md');
    Future.wait([privacyContent, termsContent])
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
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Unable to save agreement. Try again.';
        });
      }
    }
  }

  Future<void> retryAgreement() async {
    if (busy || widget.onRetry == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    final accepted = await widget.onRetry!();
    if (!mounted) return;
    if (accepted == true) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      busy = false;
      retryNeeded = accepted == null;
    });
  }

  Future<void> deleteLocalLibrary() async {
    final confirmed = await showKokeDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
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
            style: KokeButtons.destructive(context),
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

  void openDocument(bool isPrivacy) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _LegalDocumentPage(
          isPrivacy: isPrivacy,
          privacyContent: privacyContent,
          termsContent: termsContent,
        ),
      ),
    );
  }

  Widget policyLinks(
    BuildContext context,
    KokeColors colors, {
    bool showDetails = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final feedback = KokeButtonFeedback.overlay(colors.cyan);

    Widget policyRow({
      required String title,
      required String description,
      required FaIconData icon,
      required bool isPrivacy,
    }) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: KokeSpace.lg),
      leading: showDetails
          ? ExcludeSemantics(
              child: SizedBox.square(
                dimension: 32,
                child: Center(
                  child: FaIcon(icon, size: 20, color: colors.cyan),
                ),
              ),
            )
          : null,
      title: Text(title),
      titleTextStyle: textTheme.titleMedium,
      subtitle: showDetails
          ? Padding(
              padding: const EdgeInsets.only(top: KokeSpace.xs),
              child: Text(description),
            )
          : null,
      subtitleTextStyle: showDetails
          ? textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: colors.muted,
            )
          : null,
      minLeadingWidth: showDetails ? 32 : null,
      horizontalTitleGap: showDetails ? KokeSpace.md : null,
      minVerticalPadding: showDetails ? KokeSpace.lg : null,
      minTileHeight: showDetails ? 72 : null,
      titleAlignment: showDetails ? ListTileTitleAlignment.center : null,
      splashColor: showDetails ? feedback.resolve({WidgetState.pressed}) : null,
      hoverColor: showDetails ? feedback.resolve({WidgetState.hovered}) : null,
      focusColor: showDetails ? feedback.resolve({WidgetState.focused}) : null,
      trailing: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: KokeSpace.sm,
          end: KokeSpace.xs,
        ),
        child: FaIcon(
          FontAwesomeIcons.chevronRight,
          size: showDetails ? 18 : null,
          color: colors.cyan,
        ),
      ),
      onTap: busy ? null : () => openDocument(isPrivacy),
    );

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(showDetails ? KokeSpace.lg : 14),
        side: showDetails ? BorderSide(color: colors.border) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          policyRow(
            title: 'Privacy Policy',
            description: 'How K-OKE handles your data.',
            icon: FontAwesomeIcons.shield,
            isPrivacy: true,
          ),
          Divider(
            height: 1,
            color: colors.border,
            indent: KokeSpace.lg,
            endIndent: KokeSpace.lg,
          ),
          policyRow(
            title: 'Terms of Use',
            description: 'Rules for using K-OKE.',
            icon: FontAwesomeIcons.solidFileLines,
            isPrivacy: false,
          ),
        ],
      ),
    );
  }

  Widget versionFooter(BuildContext context, KokeColors colors) => Center(
    child: Text(
      'K-OKE \u2022 Version $legalPolicyVersion',
      textAlign: widget.consentRequired ? TextAlign.center : null,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: colors.muted,
        height: widget.consentRequired ? 1.5 : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final theme = Theme.of(context);
    if (widget.consentRequired) {
      final bodyStyle = theme.textTheme.bodyMedium;
      final rowFeedback = KokeButtonFeedback.overlay(colors.cyan);
      final transition = KokeMotion.duration(
        context,
        KokeButtonFeedback.transition,
      );
      final continueEnabled =
          agreed && documentsReady && !busy && widget.onAccepted != null;
      final disabledFill = theme.brightness == Brightness.dark
          ? colors.elevated
          : Color.lerp(colors.surfaceAlt, colors.border, .35)!;
      final activeFill = KokeColors.dark.primaryAction;
      final activeLabel = KokeColors.dark.onAccent;
      final consent = PopScope(
        canPop: false,
        child: Dialog(
          key: const Key('legal-consent-modal'),
          backgroundColor: colors.background,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: KokeSpace.lg,
            vertical: KokeSpace.xxl,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: colors.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: KokeSpace.xl,
                vertical: KokeSpace.xxl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'GET STARTED',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.cyan,
                      letterSpacing: .8,
                    ),
                  ),
                  const SizedBox(height: KokeSpace.sm),
                  Semantics(
                    header: true,
                    child: Text(
                      'Welcome to K-OKE',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        height: 1.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: KokeSpace.md),
                  Text(
                    'Before you get started, please review our policies.',
                    style: bodyStyle?.copyWith(color: colors.muted),
                  ),
                  const SizedBox(height: KokeSpace.xxl),
                  policyLinks(context, colors, showDetails: true),
                  if (documentsFailed) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Policy text is unavailable. Agreement is blocked.',
                      style: TextStyle(color: colors.errorText),
                    ),
                  ],
                  const SizedBox(height: KokeSpace.xl),
                  CheckboxListTile(
                    key: const Key('legal-agreement'),
                    value: agreed,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => agreed = value ?? false),
                    title: Text(
                      'I have read and agree to the Privacy Policy and Terms of Use.',
                      style: bodyStyle,
                    ),
                    activeColor: colors.cyan,
                    checkColor: colors.onAccent,
                    overlayColor: rowFeedback,
                    minTileHeight: KokeButtons.target,
                    checkboxScaleFactor: 1.2,
                    checkboxShape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(KokeSpace.xs),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: KokeSpace.xl),
                  if (retryNeeded)
                    TextButton(
                      onPressed: busy ? null : retryAgreement,
                      child: const Text('Retry loading agreement'),
                    ),
                  if (error != null)
                    Text(error!, style: TextStyle(color: colors.errorText)),
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(
                      end: continueEnabled ? activeFill : disabledFill,
                    ),
                    duration: transition,
                    curve: Curves.easeOut,
                    builder: (context, fill, child) {
                      // Keep the label legible as the fill moves between tones.
                      final transitionLabel =
                          fill == null || fill == activeFill || fill == disabledFill
                          ? null
                          : (fill.computeLuminance() >= .20
                                ? activeLabel
                                : KokeColors.dark.text);
                      return FilledButton(
                        key: const Key('legal-continue'),
                        onPressed: continueEnabled ? accept : null,
                        style: KokeButtonFeedback.style(
                          FilledButton.styleFrom(
                            backgroundColor: fill,
                            foregroundColor: transitionLabel ?? activeLabel,
                            disabledBackgroundColor: fill,
                            disabledForegroundColor:
                                transitionLabel ?? colors.muted,
                            textStyle: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                          activeLabel,
                        ).copyWith(
                          animationDuration: transition,
                          splashFactory: transition == Duration.zero
                              ? NoSplash.splashFactory
                              : InkRipple.splashFactory,
                        ),
                        child: child!,
                      );
                    },
                    child: Text(
                      busy ? 'Saving...' : 'Agree & Continue',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: KokeSpace.sm),
                  TextButton(
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.muted,
                      textStyle: theme.textTheme.labelMedium?.copyWith(
                        height: 1.4,
                      ),
                    ),
                    child: const Text('Not now'),
                  ),
                  const SizedBox(height: KokeSpace.md),
                  versionFooter(context, colors),
                ],
              ),
            ),
          ),
        ),
      );
      return Theme(
        data: theme.copyWith(
          highlightColor: colors.cyan.withValues(alpha: .08),
          splashColor: rowFeedback.resolve({WidgetState.pressed}),
          splashFactory: transition == Duration.zero
              ? NoSplash.splashFactory
              : InkRipple.splashFactory,
        ),
        child: consent,
      );
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: KokeType.toolbarHeight(context),
        title: const Text('Privacy & Legal'),
        leading: IconButton(
          tooltip: 'Close Privacy and Legal',
          onPressed: widget.onClose ?? () => Navigator.of(context).maybePop(),
          icon: const FaIcon(FontAwesomeIcons.xmark),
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
                policyLinks(context, colors),
                if (documentsFailed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Policy text is unavailable. Agreement is blocked.',
                    style: TextStyle(color: colors.errorText),
                  ),
                ],
                if (widget.onDeleteLocal != null) ...[
                  const SizedBox(height: 24),
                  TextButton.icon(
                    onPressed: deleteLocalLibrary,
                    style: KokeButtons.destructive(context),
                    icon: const FaIcon(FontAwesomeIcons.solidTrashCan),
                    label: const Text('Delete local library data'),
                  ),
                ],
                if (error != null)
                  Text(error!, style: TextStyle(color: colors.errorText)),
                const SizedBox(height: 28),
                versionFooter(context, colors),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalDocumentPage extends StatefulWidget {
  const _LegalDocumentPage({
    required this.isPrivacy,
    required this.privacyContent,
    required this.termsContent,
  });

  final bool isPrivacy;
  final Future<String> privacyContent;
  final Future<String> termsContent;

  @override
  State<_LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<_LegalDocumentPage> {
  String? error;
  Future<void> launch(String url) async {
    try {
      await openLegalLink(url);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No app can open this link on this device.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: KokeType.toolbarHeight(context),
        title: Text(widget.isPrivacy ? 'Privacy Policy' : 'Terms of Use'),
        leading: KokeButtons.appBarLeading(context),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<String>(
              future: widget.isPrivacy
                  ? widget.privacyContent
                  : widget.termsContent,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Policy text is unavailable on this installation.',
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final paragraphs = snapshot.data!.split(
                  RegExp(r'\r?\n\s*\r?\n'),
                );
                return Scrollbar(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      for (final paragraph in paragraphs)
                        if (paragraph.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              readableLegalText(paragraph).trim(),
                              style: paragraph.startsWith('# ')
                                  ? theme.textTheme.headlineSmall
                                  : paragraph.startsWith('## ')
                                  ? theme.textTheme.titleLarge?.copyWith(
                                      color: colors.cyan,
                                    )
                                  : theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.text,
                                      height: 1.5,
                                    ),
                            ),
                          ),
                      if (widget.isPrivacy)
                        Text(
                          'Data deletion: remove individual Favorites and Recently Played entries in My Library; use Connection > Unpair to remove this phone\'s pairing. TV membership, shared queue and playback history require TV-side handling. An offline TV cannot confirm deletion. Deleting K-OKE data does not delete data held by YouTube.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
                        ),
                      TextButton(
                        onPressed: () => launch(youtubeTermsUrl),
                        child: const Text('YouTube Terms of Service'),
                      ),
                      TextButton(
                        onPressed: () => launch(googlePrivacyUrl),
                        child: const Text('Google Privacy Policy'),
                      ),
                      if (!widget.isPrivacy)
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _LegalDocumentPage(
                                isPrivacy: true,
                                privacyContent: widget.privacyContent,
                                termsContent: widget.termsContent,
                              ),
                            ),
                          ),
                          child: const Text('K-OKE Privacy Policy'),
                        ),
                      TextButton(
                        onPressed: () => launch(legalContactUrl),
                        child: const Text('Email K-OKE'),
                      ),
                      if (error != null)
                        Text(error!, style: TextStyle(color: colors.errorText)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
