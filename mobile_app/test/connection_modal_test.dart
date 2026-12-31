import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/connection_modal.dart';
import 'package:koke_mobile/connection_tutorial.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';

class _ProfileModalSession extends SharedSessionConnection {
  _ProfileModalSession(this.name) {
    state = 'joined';
  }
  String? name;
  @override
  String? get nickname => name;

  @override
  bool get canInvite => state == 'joined';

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
            onReconnect: () {},
            onEditNickname: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connection_illustration')), findsNothing);
      expect(
        tester.getBottomLeft(find.byKey(const Key('connection_header'))).dy,
        lessThan(tester.getRect(find.byKey(const Key('connection_actions'))).top),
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
    'connected singer profile shows a microphone and edits in place',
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
      expect(find.text('Singer nickname'), findsOneWidget);
      expect(find.text('AJ'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Nickname: AJ · Edit'), findsNothing);
      final mic = find.descendant(
        of: card,
        matching: find.byIcon(FontAwesomeIcons.microphone.data),
      );
      final micIcon = tester.widget<FaIcon>(mic);
      expect(micIcon.color, KokeColors.dark.cyan);
      expect(micIcon.size, 20);
      final row = find.byKey(const Key('connection_nickname_row'));
      final rowRect = tester.getRect(row);
      final labelRect = tester.getRect(find.text('Singer nickname'));
      expect(labelRect.left, rowRect.left);
      expect(rowRect.top - labelRect.bottom, 8);
      expect(
        (tester.widget<DecoratedBox>(row).decoration as BoxDecoration).color,
        KokeColors.dark.surface,
      );
      final label = tester.widget<Text>(find.text('Singer nickname'));
      expect(label.style?.color, KokeColors.dark.muted);
      expect(label.style?.fontSize, 13);
      expect(label.style?.fontWeight, FontWeight.w400);
      final name = tester.widget<Text>(find.text('AJ'));
      expect(name.style?.fontSize, 16);
      expect(name.style?.fontWeight, FontWeight.w600);
      final status = find.byKey(const Key('connection_details'));
      expect(tester.getRect(status).contains(tester.getRect(card).center), isTrue);
      expect(
        tester.getTopLeft(card).dy -
            tester.getBottomLeft(find.byKey(const Key('connection_header'))).dy,
        16,
      );
      final actions = find.byKey(const Key('connection_actions'));
      await tester.scrollUntilVisible(
        actions,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final invite = find.byKey(const Key('invite_a_singer'));
      expect(tester.getRect(invite).top - tester.getRect(card).bottom, 20);
      expect(tester.getRect(actions).top - tester.getRect(invite).bottom, 12);
      final edit = tester.getRect(
        find.byKey(const Key('connection_edit_nickname')),
      );
      expect(edit.width, greaterThanOrEqualTo(48));
      expect(edit.height, greaterThanOrEqualTo(48));
      expect(rowRect.right - edit.right, 16);
      await tester.tap(find.byKey(const Key('connection_edit_nickname')));
      expect(edits, 1);
      session.rename('Jamie');
      await tester.pump();
      expect(find.text('Jamie'), findsOneWidget);

      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const longNickname = 'A singer with a long nickname';
      session.rename(longNickname);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.text(longNickname)).height,
        greaterThan(2 * 16 * 1.35),
      );
      expect(
        tester.getCenter(find.byKey(const Key('connection_edit_nickname'))).dy,
        tester.getCenter(find.text(longNickname)).dy,
      );
      expect(tester.takeException(), isNull);
    },
  );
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
    expect(find.byKey(const ValueKey(false)), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConnectionTutorial(joined: true))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(false)), findsNothing);
    expect(find.byKey(const ValueKey(true)), findsOneWidget);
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
        theme: KokeThemes.dark,
        home: ConnectionModal(
          session: session,
          onScanQr: () {},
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
      expect(scanRect.height, inInclusiveRange(48, 52));
      expect(leaveRect.height, closeTo(scanRect.height, 0.1));
      expect(scanRect.top, closeTo(leaveRect.top, 0.1));
      expect(leaveRect.left - scanRect.right, closeTo(12, 0.1));
      expect(scanRect.left, greaterThanOrEqualTo(0));
      expect(leaveRect.right, lessThanOrEqualTo(width));

      final scanIcon = tester.getRect(
        find.descendant(
          of: scan,
          matching: find.byIcon(FontAwesomeIcons.qrcode.data),
        ),
      );
      final scanLabel = tester.getRect(find.text('Scan TV QR'));
      final leaveIcon = tester.getRect(
        find.descendant(
          of: leave,
          matching: find.byIcon(FontAwesomeIcons.linkSlash.data),
        ),
      );
      final leaveLabel = tester.getRect(find.text('Unpair'));
      expect(scanIcon.height, 22);
      expect(leaveIcon.height, 20);
      expect(scanLabel.left - scanIcon.right, closeTo(8, 0.5));
      expect(leaveLabel.left - leaveIcon.right, closeTo(8, 0.5));
      expect(scanIcon.center.dy, closeTo(scanLabel.center.dy, 1));
      expect(leaveIcon.center.dy, closeTo(leaveLabel.center.dy, 1));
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
      final scan = find.widgetWithText(OutlinedButton, 'Scan TV QR');
      final unpair = find.widgetWithText(OutlinedButton, 'Unpair');
      expect(tester.getSize(scan).height, greaterThan(48));
      expect(tester.getSize(scan), tester.getSize(unpair));
      expect(
        tester.widget<Text>(find.text('Scan TV QR')).overflow,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unpaired Scan is full width and Unpair is hidden',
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
            onReconnect: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final scan = find.widgetWithText(FilledButton, 'Scan TV QR');
      final button = tester.widget<FilledButton>(scan);
      expect(find.text('Unpair'), findsNothing);
      expect(tester.getSize(scan).width, closeTo(318, .1));
      expect(tester.getSize(scan).height, greaterThanOrEqualTo(48));
      expect(button.onPressed, isNotNull);
      final style = button.style!;
      final background = style.backgroundColor!.resolve({})!;
      final foreground = style.foregroundColor!.resolve({})!;
      final contrast =
          (foreground.computeLuminance() + .05) /
          (background.computeLuminance() + .05);
      expect(background, KokeColors.dark.primaryAction);
      expect(foreground, KokeColors.dark.onAccent);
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
      expect(find.text('Scan the QR code shown on your TV to connect.'), findsOneWidget);
      expect(find.text('Paste Invitation JSON'), findsNothing);
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(
        (list.childrenDelegate as SliverChildListDelegate).children.last.key,
        const Key('connection_actions'),
      );
      expect(list.padding, const EdgeInsets.fromLTRB(20, 8, 20, 24));
      final body = find.byType(ListView);
      final bounds = tester.getRect(body);
      expect(bounds.left, closeTo(16, .5));
      expect(bounds.right, closeTo(374, .5));
      expect(bounds.center.dy, closeTo(422, .5));
      expect(bounds.height, lessThan(600));

      final header = tester.getRect(find.byKey(const Key('connection_header')));
      final close = find.byTooltip('Close connection');
      final closeBounds = tester.getRect(close);
      expect(closeBounds.right, closeTo(header.right, .5));
      expect(closeBounds.top, closeTo(header.top, .5));
      expect(closeBounds.size, const Size(48, 48));
      expect(tester.widget<FaIcon>(find.byIcon(FontAwesomeIcons.xmark.data)).size, 20);

      session.state = 'joining';
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.getRect(body).height, lessThan(bounds.height));
      expect(tester.getCenter(body).dy, closeTo(422, .5));
    },
  );

  testWidgets('connection actions remain available only in the modal', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    var scans = 0;
    var closes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionModal(
          session: session,
          onScanQr: () => scans++,
          onReconnect: () {},
          onLeave: () {},
          onClose: () => closes++,
        ),
      ),
    );
    expect(find.text('Not connected'), findsNothing);
    final dot = find.byKey(const Key('connection_status_dot'));
    expect(tester.widget<FaIcon>(dot).color, KokeColors.dark.muted);
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.byKey(const Key('connection_details')), findsNothing);
    expect(
      find.text('Scan the QR code shown on your TV to connect.'),
      findsOneWidget,
    );
    expect(find.textContaining('Status:'), findsNothing);
    expect(find.textContaining('Connected phones:'), findsNothing);
    final header = tester.getRect(find.byKey(const Key('connection_header')));
    final tutorial = tester.getRect(find.byType(ConnectionTutorial));
    final instruction = tester.getRect(
      find.text('Scan the QR code shown on your TV to connect.'),
    );
    final actions = tester.getRect(find.byKey(const Key('connection_actions')));
    expect(tutorial.top - header.bottom, closeTo(16, .01));
    expect(instruction.top - tutorial.bottom, closeTo(12, .01));
    expect(actions.top - instruction.bottom, closeTo(16, .01));
    expect(tutorial.center.dx, closeTo(actions.center.dx, .01));
    await tester.ensureVisible(find.text('Scan TV QR'));
    await tester.pump();
    await tester.tap(find.text('Scan TV QR'));
    await tester.scrollUntilVisible(
      find.byTooltip('Close connection'),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close connection'));
    expect(scans, 1);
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
    expect(tester.getSize(scan).height, greaterThanOrEqualTo(48));
    expect(tester.widget<FilledButton>(scan).onPressed, isNotNull);
    expect(
      tester.getCenter(find.text('Unpair')).dy,
      closeTo(tester.getCenter(find.text('Scan TV QR')).dy, 1),
    );
    expect(find.text('Reconnecting'), findsOneWidget);
    session.state = 'not joined';
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Paired but offline'), findsOneWidget);
    expect(find.textContaining('192.0.2.1'), findsNothing);
    expect(
      tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Unpair')).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<FaIcon>(find.byKey(const Key('connection_status_dot'))).color,
      KokeColors.dark.errorText,
    );
    session.state = 'reconnecting';
    session.notifyListeners();
    await tester.pumpAndSettle();
    await tester.tap(scan);
    expect(scans, 1);
    final unpair = find.widgetWithText(OutlinedButton, 'Unpair');
    await tester.tap(unpair);
    await tester.pumpAndSettle();
    expect(find.text('Unpair this phone?'), findsOneWidget);
    expect(leaves, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(leaves, 0);
    await tester.tap(unpair);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Unpair'));
    await tester.pumpAndSettle();
    expect(leaves, 1);
    expect(reconnects, 0);

    session.error = 'Connection refused';
    session.notifyListeners();
    await tester.pump();
    expect(find.text('Paired but offline'), findsOneWidget);
    expect(find.textContaining('192.0.2.1'), findsNothing);
    expect(find.text('Check that your TV is on and on the same Wi-Fi.'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Paired but offline')).style?.color,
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
    expect(find.textContaining('192.0.2.1'), findsNothing);
    expect(find.text('Reconnect TV'), findsNothing);
    expect(
      tester.widget<FaIcon>(find.byKey(const Key('connection_status_dot'))).color,
      KokeColors.dark.connected,
    );
    await tester.ensureVisible(find.text('Unpair'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.widgetWithText(OutlinedButton, 'Scan TV QR')).dy,
      tester.getTopLeft(find.widgetWithText(OutlinedButton, 'Unpair')).dy,
    );
    await tester.tap(unpair);
    await tester.pumpAndSettle();
    expect(find.text('Unpair this phone?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Unpair'));
    await tester.pumpAndSettle();
    expect(leaves, 2);
  });

  testWidgets(
    'retryable connection error shows an icon action beside the details',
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
      final card = find.byKey(const Key('connection_details'));
      expect(find.text('Paired but offline'), findsOneWidget);
    expect(find.textContaining('192.0.2.1'), findsNothing);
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
      expect(find.text('Reconnecting'), findsOneWidget);
      session.error = 'Connection refused';
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      session.state = 'joined';
      session.error = null;
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(find.text('Connected'), findsOneWidget);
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
        'Check that your TV is on and on the same Wi-Fi.',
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
      ('Incorrect PIN', 'Incorrect PIN', 'Use the Shared PIN shown on your TV.'),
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
    'Light Mode uses a muted status dot without an unpaired card',
    (tester) async {
      final session = SharedSessionConnection();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.light,
          home: ConnectionModal(
            session: session,
            onScanQr: () {},
            onReconnect: () {},
            onLeave: () {},
            onClose: () {},
          ),
        ),
      );
      final label = find.text('Not paired');
      final dot = find.byKey(const Key('connection_status_dot'));
      expect(label, findsOneWidget);
      expect(tester.widget<FaIcon>(dot).color, KokeColors.light.muted);
      expect(tester.widget<Text>(label).style!.fontWeight, FontWeight.w500);
      expect(find.byKey(const Key('connection_details')), findsNothing);
      expect(find.text('Unpair'), findsNothing);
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
          onReconnect: () {},
          onLeave: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Connecting'), findsOneWidget);
    final dot = find.byKey(const Key('connection_status_dot'));
    expect(
      tester.widget<FaIcon>(dot).color,
      KokeNotice.accent(KokeNoticeTone.warning),
    );
    expect(find.byType(ConnectionTutorial), findsNothing);
    session.state = 'join failed';
    session.error = 'Connection timed out';
    session.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<FaIcon>(dot).color, KokeColors.dark.muted);
    expect(find.text('Unable to connect'), findsOneWidget);
    expect(find.byType(ConnectionTutorial), findsNothing);
  });
}
