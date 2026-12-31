import 'dart:convert';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/connection_modal.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/remote_screens.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_theme.dart';

import 'accepted_legal_store.dart';

class _RecordingJoinSession extends SharedSessionConnection {
  SharedInvitation? joinedInvitation;
  String? submittedPin;

  @override
  Future<void> checkInvitationPairing(SharedInvitation invitation) async {}

  @override
  Future<void> joinQr(SharedInvitation invitation, String participantPin) async {
    joinedInvitation = invitation;
    submittedPin = participantPin;
    state = 'joined';
    notifyListeners();
  }
}

void main() {
  testWidgets('joined Home keeps logo and omits JOINED header label', (
    tester,
  ) async {
    final session = SharedSessionConnection()..state = 'joined';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(sharedSession: session)),
    );
    expect(find.byKey(const Key('official_logo')), findsOneWidget);
    expect(find.text('K-OKE'), findsOneWidget);
    expect(find.text('JOINED'), findsNothing);
  });

  testWidgets('Home reflects connection phases without moving the card', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    final saved = SharedCredential(
      'fixture-tv', 'fixture-session', 'fixture-phone', 'fixture-only',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().add(const Duration(hours: 1)),
      null,
    );
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.light,
      home: HomeScreen(sharedSession: session),
    ));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('home-action-connection'));
    final original = tester.getRect(card);
    for (final (state, paired, label) in [
      ('not joined', false, 'Connect to TV'),
      ('joining', false, 'Connecting'),
      ('reconnecting', true, 'Reconnecting'),
      ('not joined', true, 'Paired offline'),
      ('joined', true, 'Connected'),
    ]) {
      session.state = state;
      session.credential = paired ? saved : null;
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.descendant(of: card, matching: find.text(label)), findsOneWidget);
      expect(tester.getRect(card), original);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('top search uses the existing karaoke search handler', (
    tester,
  ) async {
    await tester.pumpWidget(const KokeApp(legalStore: AcceptedLegalStore(), onboardingStore: CompletedOnboardingStore()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.text('Search song title or artist'), findsOneWidget);
    expect(find.text('KARAOKE SEARCH'), findsNothing);
    expect(find.text('Search karaoke'), findsNothing);
    expect(find.text('Search'), findsNothing);
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pump();
    expect(find.byKey(const Key('floating_search_field')), findsOneWidget);
    expect(find.text('Enter a song title or artist.'), findsNothing);
    expect(find.byTooltip('Clear search query'), findsNothing);
  });

  testWidgets('four home actions share compact horizontal styling', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final kanit = FontLoader('Kanit');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        kanit.addFont(rootBundle.load('assets/fonts/Kanit-$weight.ttf'));
      }
      await kanit.load();
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    const actions = <String, String>{
      'Songbook': 'Browse',
      'Remote': 'Playback',
      'Queue': 'Up next',
      'Connection': 'Connect to TV',
    };
    for (final width in [320.0, 360.0, 393.0, 430.0]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: HomeScreen(sharedSession: session),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in actions.entries) {
        final card = find.byKey(Key('home-action-${action.key.toLowerCase()}'));
        expect(card, findsOneWidget);
        expect(tester.getSize(card).height, 84);
        final material = tester.widget<Material>(
          find.ancestor(of: card, matching: find.byType(Material)).first,
        );
        expect(material.color, KokeColors.dark.surface);
        final shape = material.shape! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(16));
        expect(shape.side.color, KokeColors.dark.border);
        final icon = find.descendant(of: card, matching: find.byType(FaIcon));
        final title = find.descendant(
          of: card,
          matching: find.text(action.key),
        );
        final subtitle = find.descendant(
          of: card,
          matching: find.text(action.value),
        );
        expect(title, findsOneWidget);
        expect(subtitle, findsOneWidget);
        expect(tester.widget<Icon>(icon).size, 22);
        expect(tester.widget<Icon>(icon).color, KokeColors.dark.navigationIcon);
        expect(
          tester.getRect(icon).right,
          lessThan(tester.getRect(title).left),
        );
        expect(tester.getRect(subtitle).right, lessThanOrEqualTo(width));
      }
      final songbook = find.byKey(const Key('home-action-songbook'));
      final remote = find.byKey(const Key('home-action-remote'));
      final queue = find.byKey(const Key('home-action-queue'));
      final connection = find.byKey(const Key('home-action-connection'));
      expect(tester.getRect(songbook).top, tester.getRect(remote).top);
      expect(tester.getRect(queue).top, tester.getRect(connection).top);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Home opens and closes the dedicated remote', (tester) async {
    await tester.pumpWidget(const KokeApp(legalStore: AcceptedLegalStore(), onboardingStore: CompletedOnboardingStore()));
    await tester.pumpAndSettle();
    expect(find.text('NOT JOINED'), findsNothing);
    final officialLogo = tester.widget<Image>(
      find.byKey(const Key('official_logo')),
    );
    expect(
      (officialLogo.image as AssetImage).assetName,
      'assets/branding/K-OKE-header.png',
    );
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.text('Scan TV QR'), findsNothing);
    expect(find.text('Not paired'), findsNothing);
    expect(find.text('Songbook'), findsOneWidget);
    expect(find.text('Remote'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);
    expect(find.text('Connection'), findsOneWidget);
    expect(find.text('Search'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('home_search_bar'))).dy,
      lessThan(tester.getTopLeft(find.text('Songbook')).dy),
    );
    final connection = find.byKey(const Key('home-action-connection'));
    await tester.tap(connection);
    await tester.tap(connection, warnIfMissed: false);
    await tester.pumpAndSettle();
    final modal = find.byType(ConnectionModal);
    expect(modal, findsOneWidget);
    final route = ModalRoute.of(tester.element(modal))!;
    expect(route.opaque, isFalse);
    expect(route.barrierDismissible, isTrue);
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.text('Scan TV QR'), findsOneWidget);
    expect(find.text('Paste Invitation JSON'), findsNothing);
    await tester.tap(find.byTooltip('Close connection'));
    await tester.pumpAndSettle();
    expect(find.text('Not paired'), findsNothing);
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Not paired'), findsNothing);
    await tester.tap(connection);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(modal, findsNothing);
    expect(connection, findsOneWidget);
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();
    final remote = find.byType(PhoneRemoteScreen);
    expect(remote, findsOneWidget);
    expect(find.text('TV not connected'), findsOneWidget);
    expect(find.text('Nothing is playing'), findsNothing);
    expect(find.text('SHARED QUEUE AND REMOTE'), findsNothing);
    await tester.tap(find.byKey(const Key('remote_open_connection')));
    await tester.pumpAndSettle();
    expect(modal, findsOneWidget);
    expect(find.text('Scan TV QR'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(modal, findsNothing);
    expect(ModalRoute.of(tester.element(remote))?.isCurrent, isTrue);
    await tester.tap(find.descendant(of: remote, matching: find.byTooltip('Back')));
    await tester.pumpAndSettle();
    expect(find.text('Remote'), findsOneWidget);
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('remote_open_queue')),
      250,
      scrollable: find
          .descendant(
            of: find.byType(PhoneRemoteScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Open Queue (0)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('remote_open_queue')));
    await tester.pumpAndSettle();
    expect(find.text('Open Connection to see the shared queue.'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(PhoneQueueScreen),
      matching: find.byTooltip('Back'),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneRemoteScreen), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(PhoneRemoteScreen)))?.isCurrent,
      isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(remote, findsNothing);
    await tester.tap(find.text('Queue'));
    await tester.pumpAndSettle();
    expect(find.text('Open Connection to see the shared queue.'), findsOneWidget);
    await tester.tap(find.text('Open Connection'));
    await tester.pumpAndSettle();
    expect(modal, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(modal, findsNothing);
    expect(find.byType(PhoneQueueScreen), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(PhoneQueueScreen),
      matching: find.byTooltip('Back'),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close songbook'), findsNothing);
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.text('SHARED QUEUE AND REMOTE'), findsNothing);
    expect(find.byTooltip('Add to queue'), findsNothing);
  });

  testWidgets('scanner result reaches the normal PIN and join flow', (tester) async {
    final session = _RecordingJoinSession();
    addTearDown(session.dispose);
    final invitation = jsonEncode({
      'protocol_version': 2,
      'type': 'session.invitation',
      'pin_required': true,
      'tv_id': 'tv-test',
      'session_id': 's' * 32,
      'invitation_id': 'i' * 24,
      'endpoint': 'wss://192.0.2.1:8766',
      'cert_sha256': base64Url.encode(List<int>.filled(32, 9)).replaceAll('=', ''),
      'token': base64Url.encode(List<int>.filled(32, 7)).replaceAll('=', ''),
      'expires_at_ms': DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
    });
    await tester.pumpWidget(
      MaterialApp(theme: KokeThemes.dark, home: HomeScreen(sharedSession: session)),
    );
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    final scan = find.text('Scan TV QR');
    await tester.ensureVisible(scan);
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final modal = find.byType(ConnectionModal);
    final modalElement = tester.element(modal);
    await tester.tap(scan);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(tester.element(modal), same(modalElement));
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.text('Join TV session'), findsNothing);

    await tester.tap(scan);
    // Supply the scanner route's result before mounting its native camera.
    navigator.pop(invitation);
    await tester.pumpAndSettle();
    expect(find.text('Join TV session'), findsOneWidget);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    final input = tester.widget<TextField>(field);
    expect(input.obscureText, isTrue);
    expect(input.maxLength, 6);
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    final join = find.widgetWithText(FilledButton, 'Join');
    expect(tester.getRect(join).bottom, lessThanOrEqualTo(440));
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(session.joinedInvitation?.tvId, 'tv-test');
    expect(session.submittedPin, '123456');
    expect(tester.element(modal), same(modalElement));
    expect(find.text('Connected'), findsWidgets);
    await tester.tap(find.byTooltip('Close connection'));
    await tester.pumpAndSettle();
    expect(modal, findsNothing);
    expect(session.state, 'joined');
    expect(tester.takeException(), isNull);
  });
}
