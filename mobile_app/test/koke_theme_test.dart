import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/connection_modal.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/main.dart';

import 'accepted_legal_store.dart';

import 'package:koke_mobile/remote_screens.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:koke_mobile/songbook/songbook_song_row.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryThemeStore implements KokeThemePreferenceStore {
  ThemeMode saved = ThemeMode.dark;

  @override
  Future<ThemeMode> read() async => saved;

  @override
  Future<void> write(ThemeMode mode) async => saved = mode;

  @override
  Future<void> close() async {}
}

void main() {
  test('approved dark and light palettes use blue interface accents', () {
    final dark = KokeColors.dark;
    expect(dark.background, const Color(0xFF111D30));
    expect(dark.surface, const Color(0xFF1B2B43));
    expect(dark.surfaceAlt, const Color(0xFF29405C));
    expect(dark.text, const Color(0xFFF1F5FA));
    expect(dark.muted, const Color(0xFFAABBD0));
    expect(dark.primaryAction, const Color(0xFF67B9D8));
    expect(dark.border, const Color(0xFF34465E));
    expect(dark.connected, const Color(0xFF48C6A5));
    expect(dark.error, const Color(0xFFFF737D));
    expect(dark.navigationIcon, dark.cyan);
    expect(dark.songNumber, dark.cyan);

    final light = KokeColors.light;
    expect(light.background, const Color(0xFFF5F7FB));
    expect(light.surface, const Color(0xFFFFFFFF));
    expect(light.surfaceAlt, const Color(0xFFEAF0F7));
    expect(light.text, const Color(0xFF172B4D));
    expect(light.muted, const Color(0xFF54677E));
    expect(light.primaryAction, const Color(0xFF1769AA));
    expect(light.active, const Color(0xFF1769AA));
    expect(light.border, const Color(0xFFD4DEEA));
    expect(light.connected, const Color(0xFF146D55));
    expect(light.error, const Color(0xFFD85A63));
    expect(light.pressedSurface, const Color(0xFFD7E6F5));
    expect(light.navigationTile, const Color(0xFFE5EEF8));
    expect(light.badge, const Color(0xFFE5EEF8));
    expect(light.onAccent, const Color(0xFFFFFFFF));
    expect(light.remoteSecondaryIcon, light.text);
    expect(light.navigationIcon, light.primaryAction);
    expect(light.songNumber, light.primaryAction);
    expect(dark.pressedSurface, dark.surfaceAlt);
    expect(dark.remoteSecondaryIcon, dark.highlight);
  });

  test('text and primary buttons meet normal text contrast in both modes', () {
    double ratio(Color first, Color second) {
      final a = first.computeLuminance() + .05;
      final b = second.computeLuminance() + .05;
      return a > b ? a / b : b / a;
    }

    for (final colors in [KokeColors.dark, KokeColors.light]) {
      expect(ratio(colors.text, colors.surface), greaterThanOrEqualTo(4.5));
      for (final surface in [
        colors.background,
        colors.surface,
        colors.surfaceAlt,
        colors.pressedSurface,
      ]) {
        expect(ratio(colors.muted, surface), greaterThanOrEqualTo(4.5));
      }
      expect(
        ratio(colors.onAccent, colors.primaryAction),
        greaterThanOrEqualTo(4.5),
      );
      final ownQueueItemBadge = Color.alphaBlend(
        colors.connected.withValues(alpha: .14),
        colors.surface,
      );
      expect(
        ratio(colors.connected, ownQueueItemBadge),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(colors.errorText, colors.surface),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('theme preference survives SQLite store recreation', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp('koke_theme_');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/theme.db';
    var store = await SqliteKokeThemePreferenceStore.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await store.read(), ThemeMode.dark);
    await store.write(ThemeMode.light);
    await store.close();
    store = await SqliteKokeThemePreferenceStore.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await store.read(), ThemeMode.light);
    await store.write(ThemeMode.dark);
    await store.close();
    store = await SqliteKokeThemePreferenceStore.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await store.read(), ThemeMode.dark);
    await store.close();
  });

  testWidgets('shared buttons use focus, hover and pressed feedback', (
    tester,
  ) async {
    final states = WidgetStatesController();
    final focus = FocusNode();
    addTearDown(states.dispose);
    addTearDown(focus.dispose);
    final previousStrategy = FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy = previousStrategy,
    );
    var activations = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.dark,
        home: Scaffold(
          body: Center(
            child: IconButton(
              tooltip: 'Test button',
              statesController: states,
              focusNode: focus,
              onPressed: () => activations++,
              icon: const Icon(Icons.check),
            ),
          ),
        ),
      ),
    );

    final button = find.byTooltip('Test button');
    final style = KokeThemes.dark.iconButtonTheme.style!;
    expect(style.animationDuration, const Duration(milliseconds: 150));
    expect(style.splashFactory, InkRipple.splashFactory);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(0, 0));
    await mouse.moveTo(tester.getCenter(button));
    await tester.pump();
    expect(states.value, contains(WidgetState.hovered));
    expect(
      style.overlayColor!.resolve(states.value),
      isNot(Colors.transparent),
    );
    await mouse.down(tester.getCenter(button));
    await tester.pump();
    expect(states.value, contains(WidgetState.pressed));
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(activations, 1);

    focus.requestFocus();
    await tester.pump();
    expect(states.value, contains(WidgetState.focused));
    expect(style.overlayColor!.resolve(states.value), isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(activations, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('button roles fit compact screens at 200% with reduced motion', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    void action() {}
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      late ThemeData applied;
      late ButtonStyle destructive;
      final colors = theme.extension<KokeColors>()!;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
            ),
            child: Builder(builder: (context) => KokeButtons.respectMotion(context, child)),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                applied = Theme.of(context);
                destructive = KokeButtons.destructiveFilled(context);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FilledButton(onPressed: action, child: const Text('Continue')),
                    FilledButton(
                      onPressed: null,
                      child: const Text('Unavailable'),
                    ),
                    FilledButton.icon(
                      onPressed: action,
                      style: KokeButtons.secondary(context),
                      icon: const FaIcon(FontAwesomeIcons.qrcode),
                      label: const Text('Scan TV QR'),
                    ),
                    OutlinedButton(onPressed: action, child: const Text('Open Queue')),
                    TextButton(onPressed: action, child: const Text('Retry')),
                    FilledButton(
                      onPressed: action,
                      style: destructive,
                      child: const Text('Delete local library'),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: action,
                      icon: const FaIcon(FontAwesomeIcons.xmark),
                    ),
                    FilledButton.icon(
                      onPressed: null,
                      icon: KokeButtons.activityIcon(
                        context, busy: true, icon: FontAwesomeIcons.shareNodes, size: 20,
                      ),
                      label: const Text('Share Invitation'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final style in [
        applied.filledButtonTheme.style!,
        applied.outlinedButtonTheme.style!,
        applied.textButtonTheme.style!,
        applied.iconButtonTheme.style!,
        destructive,
      ]) {
        expect(style.animationDuration, Duration.zero);
        expect(style.splashFactory, NoSplash.splashFactory);
        expect(style.overlayColor!.resolve({WidgetState.focused}), isNotNull);
      }
      final primary = applied.filledButtonTheme.style!;
      expect(primary.backgroundColor!.resolve({}), colors.primaryAction);
      expect(
        primary.backgroundColor!.resolve({WidgetState.disabled}),
        isNot(colors.primaryAction),
      );
      final outline = applied.outlinedButtonTheme.style!.side!;
      expect(outline.resolve({WidgetState.focused})!.width, 2);
      final foreground = destructive.foregroundColor!.resolve({})!;
      final fill = destructive.backgroundColor!.resolve({})!;
      final foregroundLuminance = foreground.computeLuminance() + .05;
      final fillLuminance = fill.computeLuminance() + .05;
      final ratio = foregroundLuminance / fillLuminance;
      expect(ratio < 1 ? 1 / ratio : ratio, greaterThanOrEqualTo(4.5));

      for (final finder in [
        find.widgetWithText(FilledButton, 'Continue'),
        find.widgetWithText(FilledButton, 'Unavailable'),
        find.widgetWithText(FilledButton, 'Scan TV QR'),
        find.widgetWithText(OutlinedButton, 'Open Queue'),
        find.widgetWithText(TextButton, 'Retry'),
        find.widgetWithText(FilledButton, 'Delete local library'),
        find.byTooltip('Close'),
        find.widgetWithText(FilledButton, 'Share Invitation'),
      ]) {
        await tester.scrollUntilVisible(finder, 120);
        final size = tester.getSize(finder);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      expect(find.byIcon(FontAwesomeIcons.solidHourglassHalf.data), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });


  testWidgets('header toggle changes theme without recreating Home', (
    tester,
  ) async {
    final store = _MemoryThemeStore();
    await tester.pumpWidget(
      KokeApp(
        themeStore: store,
        onboardingStore: const CompletedOnboardingStore(),
        legalStore: const AcceptedLegalStore(),
      ),
    );
    await tester.pump();
    final homeState = tester.state(find.byType(HomeScreen));
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );
    expect(find.byTooltip('Switch to light mode'), findsOneWidget);
    await tester.tap(find.byTooltip('Switch to light mode'));
    await tester.pumpAndSettle();
    expect(store.saved, ThemeMode.light);
    expect(find.byTooltip('Switch to dark mode'), findsOneWidget);
    expect(find.byIcon(FontAwesomeIcons.solidMoon.data), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.light,
    );
    expect(identical(homeState, tester.state(find.byType(HomeScreen))), isTrue);
    await tester.tap(find.byTooltip('Switch to dark mode'));
    await tester.pumpAndSettle();
    expect(store.saved, ThemeMode.dark);
    expect(find.byTooltip('Switch to light mode'), findsOneWidget);
  });

  testWidgets('light floating search keeps its rounded foreground surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      const KokeApp(
        initialMode: ThemeMode.light,
        onboardingStore: CompletedOnboardingStore(),
        legalStore: AcceptedLegalStore(),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('floating_search_field')),
    );
    expect(field.decoration!.filled, isFalse);
    expect(find.byTooltip('Close search'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('light theme styles Songbook row, Queue, Remote and Connection', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    const entry = SongbookEntry(
      id: 'theme-song',
      originalNumber: '1234',
      title: 'Theme Song',
      artist: 'Test Artist',
      category: 'OPM',
      sourcePage: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.light,
        home: Scaffold(
          body: SongbookSongRow(entry: entry, onSearch: () {}),
        ),
      ),
    );
    expect(
      tester
          .widget<Container>(
            find.byKey(const Key('songbook-number-theme-song')),
          )
          .decoration,
      isA<BoxDecoration>().having(
        (d) => d.color,
        'badge',
        KokeColors.light.badge,
      ),
    );
    expect(
      tester.widget<Text>(find.text('Theme Song')).style!.color,
      KokeColors.light.text,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.light,
        home: PhoneQueueScreen(
          session: session,
          onCommand: (_) async {},
          onClose: () {},
        ),
      ),
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      KokeColors.light.background,
    );
    expect(find.text('TV not connected'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.light,
        home: PhoneRemoteScreen(
          session: session,
          onCommand: (_) async {},
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      KokeColors.light.background,
    );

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
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      KokeColors.light.background,
    );
    expect(find.text('Not paired'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('light notice and dialog use intentional light surfaces', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => KokeNotice.show(
                    context,
                    content: const Text('Light notice'),
                    tone: KokeNoticeTone.success,
                  ),
                  child: const Text('Notify'),
                ),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        const AlertDialog(title: Text('Light dialog')),
                  ),
                  child: const Text('Dialog'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Notify'));
    await tester.pump();
    final notice = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(notice.backgroundColor, KokeColors.light.elevated);
    expect(
      (notice.shape as RoundedRectangleBorder).side.color,
      KokeColors.light.border,
    );
    final icon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.byIcon(FontAwesomeIcons.solidCircleCheck.data),
      ),
    );
    expect(icon.color, KokeColors.light.connected);
    await tester.tap(find.text('Dialog'));
    await tester.pumpAndSettle();
    final dialogTheme = Theme.of(tester.element(find.byType(AlertDialog)))
        .dialogTheme;
    expect(dialogTheme.backgroundColor, KokeColors.light.surface);
    expect(dialogTheme.titleTextStyle!.color, KokeColors.light.text);
  });

  testWidgets('both themes fit responsive Home widths at larger text', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
        tester.view.physicalSize = Size(width, 720);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: HomeScreen(sharedSession: session),
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: '${theme.brightness} at $width px',
        );
      }
    }
  });
}
