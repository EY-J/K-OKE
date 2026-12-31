import 'dart:ui' show ImageFilter;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_animated_items.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('only the current popup blurs its backdrop', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showKokeScreen<void>(
                context,
                (popup) => Dialog(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Sharp popup content'),
                      TextButton(
                        onPressed: () => showKokeDialog<void>(
                          context: popup,
                          builder: (_) => const AlertDialog(
                            title: Text('Confirm action'),
                          ),
                        ),
                        child: const Text('Show confirmation'),
                      ),
                      TextButton(
                        onPressed: () => showKokeBottomSheet<void>(
                          context: popup,
                          builder: (_) => const Text('Sheet content'),
                        ),
                        child: const Text('Show sheet'),
                      ),
                    ],
                  ),
                ),
                barrierDismissible: true,
              ),
              child: const Text('Open popup'),
            ),
          ),
        ),
      ),
    );

    final blur = find.byType(BackdropFilter, skipOffstage: false);
    expect(blur, findsNothing);
    await tester.tap(find.text('Open popup'));
    await tester.pumpAndSettle();
    expect(blur, findsOneWidget);
    expect(
      tester.widget<BackdropFilter>(blur).filter,
      ImageFilter.blur(sigmaX: 6, sigmaY: 6),
    );
    expect(
      find.ancestor(
        of: find.text('Sharp popup content'),
        matching: blur,
      ),
      findsNothing,
    );

    await tester.tap(find.text('Show confirmation'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm action'), findsOneWidget);
    expect(blur, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(blur, findsOneWidget);

    await tester.tap(find.text('Show sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Sheet content'), findsOneWidget);
    expect(blur, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(blur, findsOneWidget);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('Sharp popup content'), findsNothing);
    expect(blur, findsNothing);
  });


  testWidgets('press feedback is immediate and returns to rest', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KokePressScale(
            child: ColoredBox(
              color: Colors.blue,
              child: SizedBox(width: 100, height: 60),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(30, 30));
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      .975,
    );
    await gesture.up();
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('reduced motion removes transition duration and press scaling', (
    tester,
  ) async {
    late BuildContext childContext;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              childContext = context;
              return const Scaffold(
                body: KokePressScale(
                  child: ColoredBox(
                    color: Colors.blue,
                    child: SizedBox(width: 100, height: 60),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(KokeMotion.duration(childContext, KokeMotion.screen), Duration.zero);
    final gesture = await tester.startGesture(const Offset(30, 30));
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await gesture.up();
  });

  testWidgets('notice appears once and dismisses', (tester) async {
    final key = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          key: key,
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => KokeNotice.show(
                context,
                content: const Text('Added to queue'),
              ),
              child: const Text('Notify'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Notify'));
    await tester.pumpAndSettle();
    expect(find.text('Added to queue'), findsOneWidget);
    final notice = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(notice.backgroundColor, KokeNotice.surface);
    expect(notice.behavior, SnackBarBehavior.floating);
    expect(notice.duration, const Duration(seconds: 2));
    expect(notice.width, lessThan(300));
    expect(notice.margin, isNull);
    expect(
      tester
          .widget<TweenAnimationBuilder<double>>(
            find.byKey(const Key('koke_notice_fade')),
          )
          .duration,
      KokeMotion.fast,
    );
    expect(
      (notice.shape as RoundedRectangleBorder).side.color,
      KokeNotice.border,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Added to queue'), findsNothing);
  });

  testWidgets('queue-cleared notice is compact and left-aligned', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => KokeNotice.show(
                context,
                tone: KokeNoticeTone.success,
                content: const Text(
                  'Queue cleared',
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              child: const Text('Notify'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Notify'));
    await tester.pump();
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.width, lessThanOrEqualTo(340));
    expect(find.text('Upcoming songs removed'), findsNothing);
    final title = tester.widget<Text>(find.text('Queue cleared'));
    expect(title.maxLines, 1);
    expect(title.softWrap, isFalse);
    expect(tester.getSize(find.text('Queue cleared')).height, lessThan(25));
    final row = tester.widget<Row>(
      find
          .ancestor(of: find.text('Queue cleared'), matching: find.byType(Row))
          .first,
    );
    expect(row.mainAxisAlignment, MainAxisAlignment.start);
    final surface = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(Material),
    );
    expect(tester.getRect(surface.first).height, lessThan(70));
    expect(tester.takeException(), isNull);
  });
  for (final tone in KokeNoticeTone.values) {
    testWidgets('$tone uses one navy notice surface and its own accent', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => KokeNotice.show(
                    context,
                    tone: tone,
                    content: const Text(
                      'Readable notification on a narrow phone',
                    ),
                  ),
                  child: const Text('Notify'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Notify'));
      await tester.pumpAndSettle();
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, KokeNotice.surface);
      expect(bar.width, 288);
      expect(bar.duration, KokeNotice.duration(tone));
      expect(
        (bar.shape as RoundedRectangleBorder).side.color,
        KokeNotice.border,
      );
      final accentIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.byIcon(KokeNotice.icon(tone).data),
        ),
      );
      expect(accentIcon.color, KokeNotice.accent(tone));
      expect(accentIcon.size, 21);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 360.0, 393.0, 430.0]) {
    testWidgets('floating notice stays centered and compact at $width px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => KokeNotice.show(
                  context,
                  tone: KokeNoticeTone.success,
                  content: const Text(
                    'A deliberately long karaoke song title that should stay on one compact line',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                child: const Text('Notify'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Notify'));
      await tester.pumpAndSettle();
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      final expectedWidth = (width - 32).clamp(0.0, 340.0);
      expect(bar.width, expectedWidth);
      final noticeSurface = find.descendant(
        of: find.byType(SnackBar),
        matching: find.byType(Material),
      );
      final rect = tester.getRect(noticeSurface.first);
      expect(rect.width, closeTo(expectedWidth, 0.1));
      expect(rect.center.dx, closeTo(width / 2, 0.1));
      expect(rect.height, lessThan(90));
      expect(tester.takeException(), isNull);
    });
  }

  for (final theme in [KokeThemes.dark, KokeThemes.light]) {
    for (final width in [320.0, 360.0, 375.0, 390.0, 393.0, 412.0, 430.0]) {
      testWidgets('toast hugs short content in theme at $width px', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => KokeNotice.show(
                    context,
                    tone: KokeNoticeTone.success,
                    content: const Text('Playing now'),
                  ),
                  child: const Text('Notify'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Notify'));
        await tester.pump();
        final bar = tester.widget<SnackBar>(find.byType(SnackBar));
        final card = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(Material),
        );
        final rect = tester.getRect(card.first);
        final label = find.text('Playing now');
        final paragraph = tester.renderObject<RenderParagraph>(label);
        final icon = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byIcon(KokeNotice.icon(KokeNoticeTone.success).data),
        );
        final iconRect = tester.getRect(icon);
        final labelRect = tester.getRect(label);
        final textWidth = paragraph.getMaxIntrinsicWidth(double.infinity);
        expect(labelRect.width, greaterThanOrEqualTo(textWidth));
        expect(
          labelRect.height,
          closeTo(paragraph.getMaxIntrinsicHeight(double.infinity), 1),
        );
        expect(labelRect.left - iconRect.right, closeTo(8, 1));
        final remainingWidth =
            rect.width -
            textWidth -
            iconRect.width -
            (labelRect.left - iconRect.right) -
            bar.padding!.horizontal;
        expect(remainingWidth, inInclusiveRange(0, 16));
        expect(rect.width, closeTo(bar.width!, .1));
        expect(rect.center.dx, closeTo(width / 2, .1));
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(width - 16));
        expect(
          bar.backgroundColor,
          KokeColors.of(tester.element(card.first)).elevated,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('long supporting message wraps within narrow toast', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => KokeNotice.showMessage(
                context,
                tone: KokeNoticeTone.success,
                title: 'Added to queue',
                detail: 'An exceptionally long song title that needs multiple lines without clipping',
                detailMaxLines: 3,
              ),
              child: const Text('Notify'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Notify'));
    await tester.pump();
    final card = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(Material),
    );
    final rect = tester.getRect(card.first);
    expect(rect.width, lessThanOrEqualTo(288));
    expect(rect.left, greaterThanOrEqualTo(16));
    expect(rect.right, lessThanOrEqualTo(304));
    expect(rect.height, greaterThan(55));
    final detail = find.text(
      'An exceptionally long song title that needs multiple lines without clipping',
    );
    expect(tester.widget<Text>(detail).maxLines, 3);
    expect(tester.getRect(detail).right, closeTo(rect.right - 12, 3));
    expect(find.textContaining('Up next'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('floating notice stays above bottom navigation and keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: const SizedBox(height: 56),
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => KokeNotice.show(
                context,
                content: const Text('Search failed. Try again.'),
                tone: KokeNoticeTone.error,
              ),
              child: const Text('Notify'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Notify'));
    await tester.pumpAndSettle();
    final surface = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(Material),
    );
    final rect = tester.getRect(surface.first);
    expect(rect.bottom, lessThanOrEqualTo(720 - 220));
    tester.view.resetViewInsets();
    await tester.pump();
    await tester.tap(find.text('Notify'));
    await tester.pumpAndSettle();
    final noKeyboardRect = tester.getRect(surface.first);
    expect(noKeyboardRect.bottom, lessThanOrEqualTo(720 - 56));
    expect(tester.takeException(), isNull);
  });

  testWidgets('list removal and reorder track occurrence IDs', (tester) async {
    Widget screen(List<String> ids) => MaterialApp(
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            KokeAnimatedItems<String>(
              items: ids,
              idOf: (id) => id,
              itemBuilder: (context, id) => SizedBox(
                key: Key('occurrence-$id'),
                height: 50,
                child: Text(id),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(screen(['first', 'second']));
    expect(find.byKey(const Key('occurrence-first')), findsOneWidget);
    expect(find.byKey(const Key('occurrence-second')), findsOneWidget);
    await tester.pumpWidget(screen(['second']));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occurrence-first')), findsNothing);
    expect(find.byKey(const Key('occurrence-second')), findsOneWidget);
    await tester.pumpWidget(screen(['third', 'second']));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occurrence-third')), findsOneWidget);
    expect(find.byKey(const Key('occurrence-second')), findsOneWidget);
    await tester.pumpWidget(screen(['second', 'third']));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occurrence-third')), findsOneWidget);
    expect(find.byKey(const Key('occurrence-second')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
