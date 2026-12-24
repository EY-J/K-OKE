import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/connection_modal.dart';
import 'package:koke_mobile/connection_tutorial.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/main.dart';

class _ProfileModalSession extends SharedSessionConnection {
  _ProfileModalSession(this.name) {
    state = 'joined';
  }
  String? name;
  @override
  String? get nickname => name;
  void rename(String updated) {
    name = updated;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'different-TV warning preserves connected state and Unpair action',
    (tester) async {
      final session = _ProfileModalSession('AJ')
        ..joinNotice = differentTvPairingMessage
        ..credential = SharedCredential(
          'tv-a',
          's' * 32,
          'p' * 24,
          'saved-secret',
          Uri.parse('wss://192.0.2.1:8766'),
          DateTime.now().add(const Duration(hours: 1)),
          null,
        );
      addTearDown(session.dispose);
      var scans = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectionModal(
            session: session,
            onScanQr: () => scans++,
            onPasteQr: () {},
            onReconnect: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text(differentTvPairingMessage), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byType(OutlinedButton).first)
            .onPressed,
        isNotNull,
      );
      await tester.ensureVisible(find.text('Scan TV QR'));
      await tester.tap(find.text('Scan TV QR'));
      expect(scans, 1);
    },
  );

  testWidgets('Connection illustration and actions fit short and wide phones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _ProfileModalSession('AJ');
    addTearDown(session.dispose);
    for (final (width, height) in [
      (320.0, 568.0),
      (393.0, 852.0),
      (430.0, 932.0),
      (800.0, 360.0),
    ]) {
      tester.view.physicalSize = Size(width, height);
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectionModal(
            key: ValueKey('$width-$height'),
            session: session,
            onScanQr: () {},
            onPasteQr: () {},
            onReconnect: () {},
            onEditNickname: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('connection_illustration'))).height,
        lessThanOrEqualTo(height * .35 + 1),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('connection_actions')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Unpair'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$width x $height');
    }
  });

  testWidgets(
    'connected singer profile card shows initials and edits in place',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = _ProfileModalSession('AJ');
      addTearDown(session.dispose);
      var edits = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: ConnectionModal(
            session: session,
            onScanQr: () {},
            onPasteQr: () {},
            onReconnect: () {},
            onEditNickname: () => edits++,
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final card = find.byKey(const Key('connection_singer_profile_card'));
      await tester.scrollUntilVisible(
        card,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('YOUR SINGER NICKNAME'), findsOneWidget);
      expect(find.text('AJ'), findsWidgets);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Successfully connected to your TV.'), findsOneWidget);
      expect(find.text('Nickname: AJ · Edit'), findsNothing);
      expect(find.byKey(const Key('connection_singer_avatar')), findsOneWidget);
      final status = find.byKey(const Key('connection_status_card'));
      expect(
        tester.getRect(status).contains(tester.getRect(card).center),
        isTrue,
      );
      expect(
        find.descendant(of: status, matching: find.byType(Divider)),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(card).dy,
        greaterThan(tester.getTopLeft(status).dy),
      );
      final actions = find.byKey(const Key('connection_actions'));
      await tester.scrollUntilVisible(
        actions,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(status).dy, lessThan(tester.getTopLeft(actions).dy));
      final edit = tester.getRect(
        find.byKey(const Key('connection_edit_nickname')),
      );
      expect(edit.width, greaterThanOrEqualTo(48));
      expect(edit.height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const Key('connection_edit_nickname')));
      expect(edits, 1);
      session.rename('Jamie');
      await tester.pump();
      expect(find.text('Jamie'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('emulator pairing dialog fits short screen with keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: HomeScreen(sharedSession: session),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Connection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionModal), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Paste Invitation JSON'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ConnectionModal),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final paste = find.text('Paste Invitation JSON');
    await tester.ensureVisible(paste);
    await tester.pumpAndSettle();
    await tester.tap(paste.hitTestable());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AlertDialog, 'Paste Invitation JSON'), findsOneWidget);
    final qrField = tester.widget<TextField>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
    );
    expect(qrField.autocorrect, isFalse);
    expect(qrField.enableSuggestions, isFalse);
    expect(qrField.smartDashesType, SmartDashesType.disabled);
    expect(qrField.smartQuotesType, SmartQuotesType.disabled);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scan animation settles and connected visual replaces it', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ConnectionTutorial(joined: false)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
    expect(
      find.text('Scan the QR code shown on your TV to connect.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConnectionTutorial(joined: true))),
    );
    await tester.pumpAndSettle();
    expect(
      find.text("Your phone is connected. You're ready to sing!"),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connection modal fits a narrow phone and scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
          onPasteQr: () {},
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Scan the QR code shown on your TV to connect.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected actions have equal widths at phone sizes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final session = SharedSessionConnection()..state = 'joined';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
          onPasteQr: () {},
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Unpair'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpAndSettle();

      final scan = find.widgetWithText(OutlinedButton, 'Scan TV QR');
      final leave = find.widgetWithText(OutlinedButton, 'Unpair');
      final scanRect = tester.getRect(scan);
      final leaveRect = tester.getRect(leave);
      expect(scanRect.width, closeTo(leaveRect.width, 0.1));
      expect(scanRect.height, closeTo(48, 0.1));
      expect(leaveRect.height, closeTo(48, 0.1));
      expect(scanRect.top, closeTo(leaveRect.top, 0.1));
      expect(leaveRect.left - scanRect.right, closeTo(10, 0.1));
      expect(scanRect.left, greaterThanOrEqualTo(0));
      expect(leaveRect.right, lessThanOrEqualTo(width));

      final scanIcon = tester.getRect(
        find.descendant(
          of: scan,
          matching: find.byIcon(Icons.qr_code_scanner_rounded),
        ),
      );
      final scanLabel = tester.getRect(find.text('Scan TV QR'));
      final leaveIcon = tester.getRect(
        find.descendant(
          of: leave,
          matching: find.byIcon(Icons.link_off_rounded),
        ),
      );
      final leaveLabel = tester.getRect(find.text('Unpair'));
      expect(
        (scanIcon.left + scanLabel.right) / 2,
        closeTo(scanRect.center.dx, 1),
      );
      expect(
        (leaveIcon.left + leaveLabel.right) / 2,
        closeTo(leaveRect.center.dx, 1),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'connection actions remain reachable at 200% text on short phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = SharedSessionConnection()..state = 'joined';
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: ConnectionModal(
              session: session,
              onScanQr: () {},
              onPasteQr: () {},
              onReconnect: () {},
              onLeave: () {},
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Unpair'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Unpair'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unpaired actions align; only Scan is enabled and uses muted blue',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectionModal(
            session: session,
            onScanQr: () {},
            onPasteQr: () {},
            onReconnect: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final scan = find.widgetWithText(FilledButton, 'Scan TV QR');
      final button = tester.widget<FilledButton>(scan);
      final unpair = find.widgetWithText(OutlinedButton, 'Unpair');
      expect(
        tester.getSize(scan).width,
        closeTo(tester.getSize(unpair).width, 0.1),
      );
      expect(tester.getSize(scan).height, inInclusiveRange(44, 48));
      expect(tester.getSize(unpair).height, 48);
      expect(tester.getTopLeft(scan).dy, tester.getTopLeft(unpair).dy);
      expect(button.onPressed, isNotNull);
      final unpairButton = tester.widget<OutlinedButton>(unpair);
      expect(unpairButton.onPressed, isNull);
      final unpairStyle = unpairButton.style!;
      expect(unpairStyle.backgroundColor!.resolve({}), Colors.transparent);
      expect(
        unpairStyle.side!.resolve({})!.color,
        isNot(unpairStyle.side!.resolve({WidgetState.disabled})!.color),
      );
      expect(
        unpairStyle.overlayColor!.resolve({
          WidgetState.disabled,
          WidgetState.pressed,
        }),
        Colors.transparent,
      );
      final style = button.style!;
      final background = style.backgroundColor!.resolve({})!;
      final foreground = style.foregroundColor!.resolve({})!;
      final contrast =
          (foreground.computeLuminance() + .05) /
          (background.computeLuminance() + .05);
      expect(background, KokeColors.dark.navigationTile);
      expect(foreground, KokeColors.dark.cyan);
      expect(contrast < 1 ? 1 / contrast : contrast, greaterThanOrEqualTo(4.5));
      expect(
        style.backgroundColor!.resolve({WidgetState.disabled}),
        isNot(background),
      );
      expect(
        style.overlayColor!.resolve({WidgetState.pressed}),
        isNot(style.overlayColor!.resolve({})),
      );
      expect(
        style.overlayColor!.resolve({WidgetState.focused}),
        isNot(style.overlayColor!.resolve({})),
      );
      expect(find.text('Reconnect TV'), findsNothing);
      expect(find.text('Not paired'), findsOneWidget);
      expect(find.text('Connect to your TV to get started.'), findsOneWidget);
      expect(find.text('Paste Invitation JSON'), findsOneWidget);
      expect(
        tester
            .getCenter(find.widgetWithText(TextButton, 'Paste Invitation JSON'))
            .dx,
        closeTo(195, 1),
      );
    },
  );

  testWidgets('connection actions remain available only in the modal', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    var scans = 0;
    var pastes = 0;
    var closes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () => scans++,
          onPasteQr: () => pastes++,
          onReconnect: () {},
          onLeave: () {},
          onClose: () => closes++,
        ),
      ),
    );
    expect(find.text('Not connected'), findsNothing);
    expect(find.byKey(const Key('connection_status_dot')), findsNothing);
    expect(find.text('CONNECT TO TV'), findsOneWidget);
    expect(
      find.text('Scan the QR code shown on your TV to connect.'),
      findsOneWidget,
    );
    expect(find.textContaining('Status:'), findsNothing);
    expect(find.textContaining('Connected phones:'), findsNothing);
    await tester.tap(find.text('Scan TV QR'));
    await tester.scrollUntilVisible(
      find.text('Paste Invitation JSON'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste Invitation JSON'));
    await tester.scrollUntilVisible(
      find.byTooltip('Close connection'),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close connection'));
    expect(scans, 1);
    expect(pastes, 1);
    expect(closes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved pairing shows paired actions and safe status messages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    session.credential = SharedCredential(
      'TV test',
      'session',
      'participant',
      'unused',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().add(const Duration(hours: 1)),
      null,
    );
    session.state = 'reconnecting';
    var scans = 0;
    var reconnects = 0;
    var leaves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () => scans++,
          onPasteQr: () {},
          onReconnect: () => reconnects++,
          onLeave: () => leaves++,
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Reconnect TV'), findsNothing);
    expect(find.textContaining('Could not connect.'), findsNothing);
    await tester.ensureVisible(find.text('Scan TV QR'));
    await tester.pumpAndSettle();
    final scan = find.widgetWithText(FilledButton, 'Scan TV QR');
    expect(
      tester.getSize(scan).width,
      closeTo(
        tester.getSize(find.widgetWithText(OutlinedButton, 'Unpair')).width,
        0.1,
      ),
    );
    expect(tester.getSize(scan).height, inInclusiveRange(44, 48));
    expect(tester.widget<FilledButton>(scan).onPressed, isNotNull);
    expect(
      tester.getTopLeft(find.text('Unpair')).dy,
      closeTo(tester.getTopLeft(find.text('Scan TV QR')).dy, 1),
    );
    expect(find.text('Reconnecting to your TV...'), findsOneWidget);
    session.state = 'not joined';
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('TV not connected'), findsOneWidget);
    session.state = 'reconnecting';
    session.notifyListeners();
    await tester.pumpAndSettle();
    await tester.tap(scan);
    expect(scans, 1);
    await tester.tap(find.text('Unpair'));
    expect(leaves, 1);
    expect(reconnects, 0);

    session.error = 'Connection refused';
    session.notifyListeners();
    await tester.pump();
    expect(find.text('Unable to connect'), findsOneWidget);
    expect(find.text('Please try again.'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Unable to connect')).style?.color,
      KokeColors.dark.text,
    );
    session.error = null;
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Unable to connect'), findsNothing);

    session.state = 'joined';
    session.onlineParticipants = 2;
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Successfully connected to your TV.'), findsOneWidget);
    expect(find.text('Reconnect TV'), findsNothing);
    expect(find.byKey(const Key('connection_status_dot')), findsNothing);
    await tester.ensureVisible(find.text('Unpair'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.widgetWithText(OutlinedButton, 'Scan TV QR')).dy,
      tester.getTopLeft(find.widgetWithText(OutlinedButton, 'Unpair')).dy,
    );
    await tester.tap(find.text('Unpair'));
    expect(leaves, 2);
  });

  testWidgets(
    'retryable connection error shows an icon action inside the card',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = SharedSessionConnection()
        ..credential = SharedCredential(
          'TV test',
          'session',
          'participant',
          'unused',
          Uri.parse('wss://192.0.2.1:8766'),
          DateTime.now().toUtc().add(const Duration(hours: 1)),
          'A' * 43,
        )
        ..state = 'reconnecting'
        ..error = 'Connection refused';
      addTearDown(session.dispose);
      var retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectionModal(
            session: session,
            onScanQr: () {},
            onPasteQr: () {},
            onReconnect: () {
              retries++;
              session.state = 'reconnecting';
              session.error = null;
              session.notifyListeners();
            },
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final retry = find.byKey(const Key('connection_reconnect_icon'));
      final card = find.byKey(const Key('connection_status_card'));
      expect(find.text('Unable to connect'), findsOneWidget);
      expect(find.byTooltip('Reconnect to TV'), findsOneWidget);
      expect(find.text('Reconnect to TV'), findsNothing);
      expect(tester.widget<IconButton>(retry).onPressed, isNotNull);
      expect(
        tester.getTopLeft(retry).dx,
        greaterThan(tester.getCenter(card).dx),
      );
      expect(tester.getSize(retry), const Size(48, 48));
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retries, 1);
      expect(retry, findsNothing);
      expect(find.text('Reconnecting to your TV...'), findsOneWidget);
      session.error = 'Connection refused';
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      session.state = 'joined';
      session.error = null;
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(find.text('Successfully connected to your TV.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('retry icon requires a valid saved pairing and generic error', (
    tester,
  ) async {
    final session = SharedSessionConnection()
      ..state = 'reconnecting'
      ..error = 'Connection refused';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
          onPasteQr: () {},
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    final retry = find.byKey(const Key('connection_reconnect_icon'));
    expect(retry, findsNothing);
    session.credential = SharedCredential(
      'TV test',
      'session',
      'participant',
      'unused',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
      'A' * 43,
    );
    session.notifyListeners();
    await tester.pumpAndSettle();
    // An old credential may still receive a signed expiry/revocation answer
    // from its original TV, so the secure reconnect action stays available.
    expect(retry, findsOneWidget);
    session.credential = SharedCredential(
      'TV test',
      'session',
      'participant',
      'unused',
      Uri.parse('wss://192.0.2.1:8766'),
      DateTime.now().toUtc().add(const Duration(hours: 1)),
      'A' * 43,
    );
    session.error = 'Incorrect PIN';
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    session.error = 'Connection refused';
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);
  });

  testWidgets('QR, PIN, security and timeout errors use safe distinct copy', (
    tester,
  ) async {
    final session = SharedSessionConnection()..state = 'join failed';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
          onPasteQr: () {},
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    for (final (error, heading, message) in [
      (
        'TimeoutException after 0:00:06',
        'Unable to connect',
        'Please try again.',
      ),
      (
        'Shared-session QR expired; scan the current TV QR',
        'QR code expired',
        'Scan a new QR code from your TV.',
      ),
      (
        'invalid_or_expired_invitation',
        'Unable to join',
        'Check the TV PIN, or scan a new QR code from your TV.',
      ),
      ('Incorrect PIN', 'Incorrect PIN', 'Incorrect PIN. Please try again.'),
      (
        'TV certificate changed',
        'Secure connection needs attention',
        'Scan a new TV QR to reconnect securely.',
      ),
    ]) {
      session.error = error;
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.textContaining('TimeoutException'), findsNothing);
      expect(find.textContaining('certificate changed'), findsNothing);
      expect(tester.takeException(), isNull);
    }
    session.reportJoinValidationError(expired: true);
    await tester.pumpAndSettle();
    expect(find.text('QR code expired'), findsOneWidget);
    session.reportJoinValidationError(expired: false, invalidPin: true);
    await tester.pumpAndSettle();
    expect(find.text('Check the PIN'), findsOneWidget);
  });

  testWidgets(
    'Light Mode status card uses theme surfaces and neutral unpaired color',
    (tester) async {
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.light,
          home: ConnectionModal(
            session: session,
            onScanQr: () {},
            onPasteQr: () {},
            onReconnect: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final card = find.byKey(const Key('connection_status_card'));
      expect(find.text('Not paired'), findsOneWidget);
      expect(
        tester.widget<Container>(card).decoration,
        isA<BoxDecoration>().having(
          (d) => d.color,
          'color',
          KokeColors.light.surface,
        ),
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Unpair'),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('join progress clears when connection fails', (tester) async {
    final session = SharedSessionConnection()..state = 'joining';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
          onPasteQr: () {},
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Connecting to your TV...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    session.state = 'join failed';
    session.error = 'Connection timed out';
    session.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Unable to connect'), findsOneWidget);
  });
}
