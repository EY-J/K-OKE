import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/privacy_legal.dart';

import 'accepted_legal_store.dart';

class MemoryLegalStore implements LegalConsentStore {
  MemoryLegalStore([this.version]);
  String? version;
  int writes = 0;

  @override
  Future<String?> readVersion() async => version;

  @override
  Future<void> acceptVersion(String value) async {
    writes++;
    version = value;
  }
}

void main() {
  setUp(() {
    rootBundle.evict('assets/privacy.md');
    rootBundle.evict('assets/terms.md');
  });
  testWidgets(
    'fresh and old-policy installs stay gated until explicit agreement',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryLegalStore('2026-12-15');
      await tester.pumpWidget(
        KokeApp(
          legalStore: store,
          onboardingStore: const CompletedOnboardingStore(),
          homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HOME READY'), findsNothing);
      expect(find.byKey(const Key('legal-consent-modal')), findsOneWidget);
      expect(find.text(legalContactEmail), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('legal-continue')))
            .onPressed,
        isNull,
      );
      expect(store.writes, 0);
      await tester.tap(find.byKey(const Key('legal-agreement')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('legal-continue')));
      await tester.pumpAndSettle();
      expect(store.version, legalPolicyVersion);
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byKey(const Key('legal-consent-modal')), findsNothing);
    },
  );

  testWidgets(
    'compact welcome opens both full policies without granting consent',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryLegalStore();
      final links = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AndroidLegalConsentStore.channel, (
        call,
      ) async {
        expect(call.method, 'openLink');
        links.add(call.arguments as String);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          AndroidLegalConsentStore.channel,
          null,
        ),
      );

      Widget app() => KokeApp(
        legalStore: store,
        onboardingStore: const CompletedOnboardingStore(),
        homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
      );
      final agreement = find.byKey(const Key('legal-agreement'));
      final continueButton = find.byKey(const Key('legal-continue'));
      bool enabled() =>
          tester.widget<FilledButton>(continueButton).onPressed != null;

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Welcome to K-OKE'), findsOneWidget);
      expect(
        find.text('Before you get started, please review our policies.'),
        findsOneWidget,
      );
      expect(
        find.text('K-OKE \u2022 Version $legalPolicyVersion'),
        findsOneWidget,
      );
      expect(find.text('Email K-OKE'), findsNothing);
      expect(tester.widget<CheckboxListTile>(agreement).value, isFalse);
      expect(enabled(), isFalse);

      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('K-OKE Privacy Policy'), findsOneWidget);
      expect(
        find.textContaining(
          'K-OKE is an Android Phone and Android TV karaoke application.',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(find.text('Email K-OKE'), 250);
      expect(
        find.textContaining('Data deletion: remove individual Favorites'),
        findsOneWidget,
      );
      await tester.tap(find.text('Email K-OKE'));
      await tester.pumpAndSettle();
      expect(links, [legalContactUrl]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.writes, 0);
      expect(enabled(), isFalse);

      await tester.tap(
        find.text(
          'I have read and agree to the Privacy Policy and Terms of Use.',
        ),
      );
      await tester.pumpAndSettle();
      expect(enabled(), isTrue);
      await tester.tap(find.text('Terms of Use'));
      await tester.pumpAndSettle();
      expect(find.text('K-OKE Terms of Use'), findsOneWidget);
      expect(
        find.textContaining('K-OKE helps people find public karaoke videos'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('YouTube Terms of Service'),
        200,
      );
      await tester.tap(find.text('YouTube Terms of Service'));
      await tester.scrollUntilVisible(find.text('Google Privacy Policy'), 100);
      await tester.tap(find.text('Google Privacy Policy'));
      await tester.pumpAndSettle();
      expect(links, [legalContactUrl, youtubeTermsUrl, googlePrivacyUrl]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(agreement).value, isTrue);
      expect(store.writes, 0);
      await tester.tap(agreement);
      await tester.pumpAndSettle();
      expect(enabled(), isFalse);
      await tester.tap(agreement);
      await tester.pumpAndSettle();
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(store.writes, 1);
      expect(store.version, legalPolicyVersion);
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byKey(const Key('legal-consent-modal')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('HOME READY'), findsOneWidget);
      expect(find.byKey(const Key('legal-consent-modal')), findsNothing);
      expect(store.writes, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('consent policies and actions fit compact scaled screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final (width, height, scale) in [
      (320.0, 568.0, 2.0),
      (390.0, 844.0, 1.3),
      (568.0, 320.0, 1.5),
    ]) {
      tester.view.physicalSize = Size(width, height);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final store = MemoryLegalStore();
      await tester.pumpWidget(
        KokeApp(
          key: ValueKey(width),
          legalStore: store,
          onboardingStore: const CompletedOnboardingStore(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome to K-OKE'), findsOneWidget);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      for (final title in ['Privacy Policy', 'Terms of Use']) {
        final link = find.widgetWithText(ListTile, title);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        final chevron = find.descendant(
          of: link,
          matching: find.byIcon(Icons.chevron_right),
        );
        expect(
          tester.getRect(link).right - tester.getRect(chevron).right,
          greaterThanOrEqualTo(16),
        );
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AppBar, title), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      final agree = find.byKey(const Key('legal-continue'));
      await tester.ensureVisible(agree);
      expect(tester.widget<FilledButton>(agree).onPressed, isNull);
      final check = find.byKey(const Key('legal-agreement'));
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      await tester.ensureVisible(agree);
      expect(tester.widget<FilledButton>(agree).onPressed, isNotNull);
      await tester.ensureVisible(
        find.text('K-OKE \u2022 Version $legalPolicyVersion'),
      );
      expect(find.text('Not now'), findsOneWidget);
      expect(store.writes, 0);
      expect(
        tester.takeException(),
        isNull,
        reason: '${width}x$height at $scale',
      );
    }
  });

  testWidgets(
    'Not now dismisses without access and prompts on resume or relaunch',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryLegalStore();
      var homeBuilds = 0;
      Widget app() => KokeApp(
        legalStore: store,
        onboardingStore: const CompletedOnboardingStore(),
        homeBuilder: (_) {
          homeBuilds++;
          return const Scaffold(body: Text('HOME READY'));
        },
      );
      final modal = find.byKey(const Key('legal-consent-modal'));
      final agreement = find.byKey(const Key('legal-agreement'));
      final notNow = find.text('Not now');

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      expect(homeBuilds, 0);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);

      await tester.ensureVisible(agreement);
      await tester.tap(agreement);
      await tester.pumpAndSettle();
      await tester.ensureVisible(notNow);
      await tester.tap(notNow);
      await tester.pumpAndSettle();
      expect(modal, findsNothing);
      expect(find.text('Review policies'), findsOneWidget);
      expect(store.version, isNull);
      expect(store.writes, 0);
      expect(homeBuilds, 0);

      await tester.tap(find.text('Review policies'));
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(agreement).value, isFalse);
      await tester.ensureVisible(notNow);
      await tester.tap(notNow);
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(agreement).value, isFalse);
      await tester.ensureVisible(notNow);
      await tester.tap(notNow);
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(modal, findsOneWidget);
      expect(tester.widget<CheckboxListTile>(agreement).value, isFalse);
      expect(store.writes, 0);
      expect(homeBuilds, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'startup skeleton disappears without constructing Home before consent read',
    (tester) async {
      final store = _PendingLegalStore();
      var homeBuilds = 0;
      await tester.pumpWidget(
        KokeApp(
          legalStore: store,
          onboardingStore: const CompletedOnboardingStore(),
          homeBuilder: (_) {
            homeBuilds++;
            return const Scaffold(body: Text('HOME READY'));
          },
        ),
      );
      expect(find.byKey(const Key('koke_home_skeleton')), findsOneWidget);
      expect(homeBuilds, 0);
      store.pending.complete(legalPolicyVersion);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('koke_home_skeleton')), findsNothing);
      expect(find.text('HOME READY'), findsOneWidget);
      expect(store.writes, 0);
    },
  );
  testWidgets('accepted current version skips the gate after restart', (
    tester,
  ) async {
    final store = MemoryLegalStore(legalPolicyVersion);
    await tester.pumpWidget(
      KokeApp(
        legalStore: store,
        onboardingStore: const CompletedOnboardingStore(),
        homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HOME READY'), findsOneWidget);
    expect(store.writes, 0);
  });

  testWidgets('consent read failure leaves features closed', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _FailingStore();
    await tester.pumpWidget(
      KokeApp(
        legalStore: store,
        onboardingStore: const CompletedOnboardingStore(),
        homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HOME READY'), findsNothing);
    expect(find.text('Retry loading agreement'), findsOneWidget);
  });

  testWidgets('local library deletion requires confirmation', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var deletions = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PrivacyLegalPage(
          consentRequired: false,
          onDeleteLocal: () async {
            deletions++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete local library data'));
    await tester.pumpAndSettle();
    expect(deletions, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deletions, 0);
    await tester.tap(find.text('Delete local library data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete local library'));
    await tester.pumpAndSettle();
    expect(deletions, 1);
  });
}

class _FailingStore implements LegalConsentStore {
  @override
  Future<String?> readVersion() async => throw StateError('read unavailable');

  @override
  Future<void> acceptVersion(String version) async =>
      throw StateError('write unavailable');
}

class _PendingLegalStore extends MemoryLegalStore {
  final pending = Completer<String?>();
  @override
  Future<String?> readVersion() => pending.future;
}
