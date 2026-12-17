import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/privacy_legal.dart';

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
          homeBuilder: (_) => const Scaffold(body: Text('HOME READY')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HOME READY'), findsNothing);
      expect(find.text('Privacy & Legal'), findsOneWidget);
      expect(find.text(legalContactEmail), findsOneWidget);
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
    },
  );

  testWidgets('accepted current version skips the gate after restart', (
    tester,
  ) async {
    final store = MemoryLegalStore(legalPolicyVersion);
    await tester.pumpWidget(
      KokeApp(
        legalStore: store,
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
