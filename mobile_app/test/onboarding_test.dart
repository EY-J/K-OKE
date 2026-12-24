import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/onboarding.dart';
import 'package:koke_mobile/privacy_legal.dart';
import 'package:material_ui/material_ui.dart';

class _LegalStore implements LegalConsentStore {
  _LegalStore([this.version]);

  String? version;

  @override
  Future<String?> readVersion() async => version;

  @override
  Future<void> acceptVersion(String value) async => version = value;
}

class _OnboardingStore implements OnboardingStore {
  _OnboardingStore({required this.fresh});

  final bool fresh;
  bool launched = false;
  bool fail = false;
  OnboardingOutcome? outcome;

  @override
  Future<bool> claimFirstLaunch() async {
    if (launched) return false;
    launched = true;
    return fresh;
  }

  @override
  Future<void> complete(OnboardingOutcome outcome) async {
    if (fail) throw StateError('Fixture persistence failure');
    this.outcome = outcome;
  }
}

Widget _app(_LegalStore legal, _OnboardingStore onboarding) => KokeApp(
  legalStore: legal,
  onboardingStore: onboarding,
  homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
);

Future<void> _agree(WidgetTester tester) async {
  final agreement = find.byKey(const Key('legal-agreement'));
  final continueButton = find.byKey(const Key('legal-continue'));
  await tester.ensureVisible(agreement);
  await tester.pumpAndSettle();
  final checkbox = find.descendant(
    of: agreement,
    matching: find.byType(Checkbox),
  );
  await tester.tap(checkbox.hitTestable());
  await tester.pumpAndSettle();
  expect(tester.widget<CheckboxListTile>(agreement).value, isTrue);
  expect(find.textContaining('Policy text is unavailable'), findsNothing);
  await tester.ensureVisible(continueButton);
  await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);
  await tester.tap(continueButton);
  await tester.pumpAndSettle();
}

Future<void> _restart(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    rootBundle.evict('assets/privacy.md');
    rootBundle.evict('assets/terms.md');
  });

  testWidgets(
    'fresh consent gates the tutorial, then next and swipe finish it',
    (tester) async {
      final legal = _LegalStore();
      final onboarding = _OnboardingStore(fresh: true);
      Widget app() => _app(legal, onboarding);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(find.text('Welcome to K-OKE'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      expect(find.text('HOME READY'), findsNothing);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsNothing);
      expect(onboarding.outcome, isNull);
      await tester.tap(find.text('Review policies'));
      await tester.pumpAndSettle();
      await _agree(tester);

      expect(legal.version, legalPolicyVersion);
      expect(find.text('Connect your TV'), findsOneWidget);
      expect(find.text('HOME READY'), findsNothing);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Find your song'), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('onboarding-pages')),
        const Offset(-580, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sing together'), findsOneWidget);

      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(find.text('HOME READY'), findsOneWidget);
      expect(onboarding.outcome, OnboardingOutcome.completed);

      await _restart(tester, app());
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
    },
  );

  testWidgets('Skip records the outcome and the next launch goes to Home', (
    tester,
  ) async {
    final legal = _LegalStore();
    final onboarding = _OnboardingStore(fresh: true);
    Widget app() => _app(legal, onboarding);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await _agree(tester);
    expect(find.text('Connect your TV'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('HOME READY'), findsOneWidget);
    expect(onboarding.outcome, OnboardingOutcome.skipped);

    await _restart(tester, app());
    expect(find.text('HOME READY'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('closing the app mid-tour does not show it on the next launch', (
    tester,
  ) async {
    final legal = _LegalStore();
    final onboarding = _OnboardingStore(fresh: true);
    Widget app() => _app(legal, onboarding);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await _agree(tester);
    expect(find.text('Connect your TV'), findsOneWidget);
    expect(onboarding.outcome, isNull);

    await _restart(tester, app());
    expect(find.text('HOME READY'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(onboarding.outcome, isNull);
  });

  testWidgets(
    'deferring consent to another launch still requires the agreement',
    (tester) async {
      final legal = _LegalStore();
      final onboarding = _OnboardingStore(fresh: true);
      Widget app() => _app(legal, onboarding);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsNothing);
      expect(find.text('HOME READY'), findsNothing);

      await _restart(tester, app());
      expect(find.text('Welcome to K-OKE'), findsOneWidget);
      await _agree(tester);
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(onboarding.outcome, isNull);
    },
  );

  testWidgets(
    'an existing user accepts an outdated policy without forced onboarding',
    (tester) async {
      final legal = _LegalStore('2026-12-15');
      final onboarding = _OnboardingStore(fresh: false);
      await tester.pumpWidget(_app(legal, onboarding));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsNothing);
      await _agree(tester);
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(onboarding.outcome, isNull);
    },
  );

  testWidgets(
    'existing Home keeps its theme and legal actions without a tour shortcut',
    (tester) async {
      final legal = _LegalStore(legalPolicyVersion);
      final onboarding = _OnboardingStore(fresh: false);
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        KokeApp(
          legalStore: legal,
          onboardingStore: onboarding,
          homeBuilder: (_) =>
              HomeScreen(sharedSession: session, onToggleTheme: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.text('Getting Started'), findsNothing);
      expect(find.byKey(const Key('theme_toggle')), findsOneWidget);
      expect(onboarding.outcome, isNull);
    },
  );

  testWidgets(
    'compact reduced-motion tour keeps large text and exits after a save retry',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _OnboardingStore(fresh: true)..fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: OnboardingScreen(onFinish: store.complete),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Connect your TV'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(find.text('Find your song'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(find.text('Sing together'), findsOneWidget);
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save your progress. Please try again.'),
        findsOneWidget,
      );
      expect(store.outcome, isNull);
      store.fail = false;
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(store.outcome, OnboardingOutcome.skipped);
      expect(tester.takeException(), isNull);
    },
  );
}
