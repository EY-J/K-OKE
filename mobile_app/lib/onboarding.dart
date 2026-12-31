import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'koke_motion.dart';
import 'koke_theme.dart';
import 'koke_ui_tokens.dart';

enum OnboardingOutcome { completed, skipped }

abstract class OnboardingStore {
  Future<bool> claimFirstLaunch();
  Future<void> complete(OnboardingOutcome outcome);
}

class AndroidOnboardingStore implements OnboardingStore {
  const AndroidOnboardingStore();

  static const channel = MethodChannel('com.koke.mobile/onboarding');

  @override
  Future<bool> claimFirstLaunch() async =>
      await channel.invokeMethod<bool>('claimFirstLaunch') ?? false;

  @override
  Future<void> complete(OnboardingOutcome outcome) =>
      channel.invokeMethod<void>('complete', outcome.name);
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinish});

  final Future<void> Function(OnboardingOutcome) onFinish;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const slides = [
    (
      title: 'Connect your TV',
      description: 'Scan the QR code displayed on your TV.',
      icon: FontAwesomeIcons.qrcode,
      badge: FontAwesomeIcons.mobileScreenButton,
    ),
    (
      title: 'Find your song',
      description: 'Search for your favorites and add them to the queue.',
      icon: FontAwesomeIcons.listUl,
      badge: FontAwesomeIcons.magnifyingGlass,
    ),
    (
      title: 'Sing together',
      description: 'Invite friends, take turns, and enjoy karaoke together.',
      icon: FontAwesomeIcons.microphone,
      badge: FontAwesomeIcons.users,
    ),
  ];

  final controller = PageController();
  int page = 0;
  bool saving = false;
  bool saveFailed = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void next() {
    if (page == slides.length - 1) {
      finish(OnboardingOutcome.completed);
      return;
    }
    if (KokeMotion.reduced(context)) {
      controller.jumpToPage(page + 1);
    } else {
      controller.animateToPage(
        page + 1,
        duration: KokeMotion.screen,
        curve: KokeMotion.enter,
      );
    }
  }

  Future<void> finish(OnboardingOutcome outcome) async {
    if (saving) return;
    setState(() {
      saving = true;
      saveFailed = false;
    });
    try {
      await widget.onFinish(outcome);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: KokeSpace.lg),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: saving
                          ? null
                          : () => finish(OnboardingOutcome.skipped),
                      child: const Text('Skip'),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    key: const Key('onboarding-pages'),
                    controller: controller,
                    itemCount: slides.length,
                    onPageChanged: (value) => setState(() => page = value),
                    itemBuilder: (context, index) {
                      final slide = slides[index];
                      return LayoutBuilder(
                        builder: (context, size) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: size.maxHeight,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(KokeSpace.xl),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _OnboardingArtwork(
                                    icon: slide.icon,
                                    badge: slide.badge,
                                    height: (size.maxHeight * .48).clamp(
                                      88.0,
                                      210.0,
                                    ),
                                  ),
                                  const SizedBox(height: KokeSpace.xl),
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      slide.title,
                                      textAlign: TextAlign.center,
                                      style: text.headlineLarge,
                                    ),
                                  ),
                                  const SizedBox(height: KokeSpace.md),
                                  Text(
                                    slide.description,
                                    textAlign: TextAlign.center,
                                    style: text.bodyLarge?.copyWith(
                                      color: colors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KokeSpace.xxl,
                    KokeSpace.sm,
                    KokeSpace.xxl,
                    KokeSpace.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        label: 'Page ${page + 1} of ${slides.length}',
                        liveRegion: true,
                        child: ExcludeSemantics(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (
                                var index = 0;
                                index < slides.length;
                                index++
                              )
                                AnimatedContainer(
                                  duration: KokeMotion.duration(
                                    context,
                                    KokeMotion.standard,
                                  ),
                                  curve: KokeMotion.enter,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: KokeSpace.xs,
                                  ),
                                  width: index == page ? 22 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: index == page
                                        ? colors.cyan
                                        : colors.border,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (saveFailed) ...[
                        const SizedBox(height: KokeSpace.sm),
                        Text(
                          'Could not save your progress. Please try again.',
                          style: text.bodySmall?.copyWith(
                            color: colors.errorText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: KokeSpace.lg),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: saving ? null : next,
                        child: Text(
                          page == slides.length - 1 ? 'Get Started' : 'Next',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingArtwork extends StatelessWidget {
  const _OnboardingArtwork({
    required this.icon,
    required this.badge,
    required this.height,
  });

  final FaIconData icon;
  final FaIconData badge;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = KokeColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 230,
            height: 188,
            child: Stack(
              children: [
                Align(
                  alignment: const Alignment(-.24, -.17),
                  child: FaIcon(icon, size: 65, color: colors.cyan),
                ),
                Align(
                  alignment: const Alignment(.55, .46),
                  child: FaIcon(badge, size: 35, color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
