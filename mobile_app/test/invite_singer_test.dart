import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/connection_modal.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:material_ui/material_ui.dart';

class _InviteSession extends SharedSessionConnection {
  bool authorized = false;
  bool expired = false;
  int requests = 0;

  @override
  bool get canInvite => state == 'joined' && authorized;

  @override
  bool canShareInvitation(SingerInvitation invitation) => canInvite && !expired;

  @override
  Future<SingerInvitation> requestSingerInvitation() async {
    requests++;
    expired = false;
    return SingerInvitation(
      '{"fixture":$requests}',
      '246810',
      DateTime.now().add(const Duration(minutes: 5)),
      1,
    );
  }

  void refreshUi() => notifyListeners();
}

void main() {
  testWidgets('invites require authorization and share only the QR image', (
    tester,
  ) async {
    final session = _InviteSession();
    addTearDown(session.dispose);
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGP4DwABAQEAsTj2FAAAAABJRU5ErkJggg==',
    );
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.koke.mobile/invitation');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'renderQr' ? png : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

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
    final invite = find.byKey(const Key('invite_a_singer'));
    expect(invite, findsNothing);
    session.state = 'joined';
    session.refreshUi();
    await tester.pumpAndSettle();
    expect(invite, findsNothing);
    session.authorized = true;
    session.refreshUi();
    await tester.pumpAndSettle();
    final actions = find.byKey(const Key('connection_actions'));
    await tester.ensureVisible(actions);
    final scan = find.widgetWithText(OutlinedButton, 'Scan TV QR');
    final unpair = find.widgetWithText(OutlinedButton, 'Unpair');
    final inviteBounds = tester.getRect(invite);
    final actionBounds = tester.getRect(actions);
    expect(tester.widget(invite), isA<FilledButton>());
    expect(inviteBounds.left, actionBounds.left);
    expect(inviteBounds.right, actionBounds.right);
    expect(inviteBounds.bottom, lessThan(actionBounds.top));
    expect(tester.getTopLeft(scan).dy, tester.getTopLeft(unpair).dy);
    expect(tester.getRect(scan).right, lessThan(tester.getRect(unpair).left));

    await tester.ensureVisible(invite);
    await tester.tap(invite);
    await tester.pumpAndSettle();

    final share = find.byKey(const Key('share_singer_invitation'));
    expect(find.textContaining('Shared PIN'), findsOneWidget);
    expect(find.textContaining('Expires in'), findsOneWidget);
    expect(calls.single.method, 'renderQr');
    await tester.ensureVisible(share);
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(calls.last.method, 'shareQr');
    expect(calls.last.arguments, isA<Uint8List>());
    expect(calls.last.arguments, orderedEquals(png));

    session.expired = true;
    session.refreshUi();
    await tester.pumpAndSettle();
    expect(share, findsNothing);
    expect(find.textContaining('Shared PIN'), findsNothing);
    final renew = find.byKey(const Key('renew_singer_invitation'));
    await tester.ensureVisible(renew);
    await tester.tap(renew);
    await tester.pumpAndSettle();
    expect(session.requests, 2);
    expect(share, findsOneWidget);

    session.state = 'reconnecting';
    session.refreshUi();
    await tester.pumpAndSettle();
    expect(share, findsNothing);
    expect(find.textContaining('Shared PIN'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
