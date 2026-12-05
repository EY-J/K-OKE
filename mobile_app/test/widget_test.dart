import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/remote_screens.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_theme.dart';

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

  testWidgets('top search uses the existing karaoke search handler', (
    tester,
  ) async {
    await tester.pumpWidget(const KokeApp());
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.text('Search song title or artist'), findsOneWidget);
    expect(find.text('KARAOKE SEARCH'), findsNothing);
    expect(find.text('Search karaoke'), findsNothing);
    expect(find.text('Search'), findsNothing);
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pump();
    expect(find.text('Enter a song title or artist.'), findsOneWidget);
  });

  testWidgets('four home actions share compact horizontal styling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    const actions = <String, String>{
      'Songbook': 'Browse songs',
      'Remote': 'Control playback',
      'Queue': 'Upcoming songs',
      'Connection': 'Join or manage TV',
    };
    for (final width in [320.0, 360.0, 393.0, 430.0]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(sharedSession: session)),
      );
      await tester.pumpAndSettle();
      for (final action in actions.entries) {
        final card = find.byKey(Key('home-action-${action.key.toLowerCase()}'));
        expect(card, findsOneWidget);
        expect(tester.getSize(card).height, 88);
        expect(
          tester
              .widget<Material>(
                find.ancestor(of: card, matching: find.byType(Material)).first,
              )
              .color,
          KokeColors.dark.surface,
        );
        final icon = find.descendant(of: card, matching: find.byType(Icon));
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
        expect(tester.widget<Icon>(icon).size, 23);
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
    await tester.pumpWidget(const KokeApp());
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
    expect(find.text('CONNECT TO TV'), findsNothing);
    expect(find.text('Songbook'), findsOneWidget);
    expect(find.text('Remote'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);
    expect(find.text('Connection'), findsOneWidget);
    expect(find.text('Search'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('home_search_bar'))).dy,
      lessThan(tester.getTopLeft(find.text('Songbook')).dy),
    );
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO TV'), findsOneWidget);
    expect(find.text('Scan TV QR'), findsOneWidget);
    expect(find.text('Paste session QR (emulator)'), findsOneWidget);
    await tester.tap(find.byTooltip('Close connection'));
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO TV'), findsNothing);
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('CONNECT TO TV'), findsNothing);
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();
    expect(find.text('TV Remote'), findsOneWidget);
    expect(find.text('Nothing is playing'), findsOneWidget);
    expect(find.text('SHARED QUEUE AND REMOTE'), findsNothing);
    await tester.tap(find.byTooltip('Close remote'));
    await tester.pumpAndSettle();
    expect(find.text('Remote'), findsOneWidget);
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('OPEN QUEUE (0)'));
    await tester.tap(find.text('OPEN QUEUE (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming songs'), findsOneWidget);
    await tester.tap(find.byTooltip('Close queue'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneRemoteScreen), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(PhoneRemoteScreen)))?.isCurrent,
      isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('TV Remote'), findsNothing);
    await tester.tap(find.text('Queue'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming songs'), findsOneWidget);
    await tester.tap(find.byTooltip('Close queue'));
    await tester.pumpAndSettle();
    expect(find.text('SONGBOOK'), findsNothing);
    expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
    expect(find.text('SHARED QUEUE AND REMOTE'), findsNothing);
    expect(find.text('Add to queue'), findsNothing);
  });

  testWidgets(
    'manual emulator offer dialog closes without controller lifecycle errors',
    (tester) async {
      await tester.pumpWidget(const KokeApp());
      await tester.tap(find.text('Connection'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Paste session QR (emulator)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste session QR (emulator)'));
      await tester.pumpAndSettle();
      expect(find.text('Emulator pairing input'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'invalid',
      );
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
