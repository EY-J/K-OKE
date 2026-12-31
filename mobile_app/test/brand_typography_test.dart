import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_ui_tokens.dart';
import 'package:koke_mobile/main.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader(KokeType.fontFamily);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Kanit-$weight.ttf'));
    }
    await loader.load();
  });

  test('brand and interface share the Phone text theme', () {
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      final text = theme.textTheme;
      for (final style in [
        text.headlineLarge!,
        text.headlineMedium!,
        text.headlineSmall!,
        text.titleLarge!,
        text.titleMedium!,
        text.titleSmall!,
        text.bodyLarge!,
        text.bodyMedium!,
        text.bodySmall!,
        text.labelLarge!,
        text.labelMedium!,
        text.labelSmall!,
      ]) {
        expect(style.fontFamily, 'Kanit');
        expect(style.fontFamilyFallback, ['Roboto']);
        expect(style.letterSpacing, inInclusiveRange(.1, .25));
        expect(
          style.fontWeight,
          isIn([
            FontWeight.w400,
            FontWeight.w500,
            FontWeight.w600,
            FontWeight.w700,
          ]),
        );
      }
      expect(text.headlineLarge!.fontWeight, FontWeight.w600);
      expect(text.headlineMedium!.fontWeight, FontWeight.w600);
      expect(text.titleLarge!.fontWeight, FontWeight.w600);
      expect(text.titleMedium!.fontWeight, FontWeight.w600);
      expect(text.bodyMedium!.fontWeight, FontWeight.w400);
      expect(text.bodySmall!.fontWeight, FontWeight.w400);
      expect(text.labelLarge!.fontWeight, FontWeight.w600);
      expect(text.labelMedium!.fontWeight, FontWeight.w500);
      expect(text.headlineMedium!.fontSize, inInclusiveRange(26, 28));
      expect(text.titleLarge!.fontSize, inInclusiveRange(20, 22));
      expect(text.titleMedium!.fontSize, inInclusiveRange(16, 18));
      expect(text.bodyMedium!.fontSize, inInclusiveRange(15, 16));
      expect(text.labelLarge!.fontSize, inInclusiveRange(14, 16));
    }
  });

  testWidgets('brand and navigation card typography fit both themes', (
    tester,
  ) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      for (final (width, scale) in [
        (320.0, 1.0),
        (320.0, 1.5),
        (320.0, 2.0),
        (360.0, 1.0),
        (360.0, 1.5),
        (375.0, 1.5),
        (390.0, 1.5),
        (412.0, 1.5),
        (430.0, 1.5),
        (430.0, 2.0),
      ]) {
        tester.view.physicalSize = Size(width, 720);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: HomeScreen(sharedSession: session, onToggleTheme: () {}),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final logo = tester.widget<Image>(
          find.byKey(const Key('official_logo')),
        );
        expect(
          logo.image,
          isA<AssetImage>().having(
            (image) => image.assetName,
            'official transparent cutout',
            'assets/branding/K-OKE-header.png',
          ),
        );
        expect(logo.width, 84);
        expect(logo.height, 84);
        final brand = tester.widget<Text>(find.text('K-OKE'));
        expect(brand.style!.fontFamily, KokeType.fontFamily);
        expect(
          brand.style!.color,
          KokeColors.of(tester.element(find.text('K-OKE'))).text,
        );
        if (scale == 2) {
          final songbook = find.byKey(const Key('home-action-songbook'));
          final remote = find.byKey(const Key('home-action-remote'));
          expect(tester.getSize(songbook).width, greaterThan(width - 48));
          expect(
            tester.getRect(songbook).bottom,
            lessThan(tester.getRect(remote).top),
          );
        }
        for (final (label, subtitle, icon) in [
          ('Songbook', 'Browse', FontAwesomeIcons.bookOpen),
          ('Remote', 'Playback', FontAwesomeIcons.sliders),
          ('Queue', 'Up next', FontAwesomeIcons.listUl),
          ('Connection', 'Connect to TV', FontAwesomeIcons.towerBroadcast),
        ]) {
          final titleText = find.text(label);
          final subtitleText = find.text(subtitle);
          final titleStyle = tester.widget<Text>(titleText).style!;
          final subtitleStyle = tester.widget<Text>(subtitleText).style!;
          expect(titleStyle.fontFamily, KokeType.fontFamily);
          expect(titleStyle.fontSize, 14);
          expect(titleStyle.fontWeight, FontWeight.w600);
          expect(subtitleStyle.fontFamily, KokeType.fontFamily);
          expect(subtitleStyle.fontSize, 13);
          expect(
            tester.renderObject<RenderParagraph>(titleText).didExceedMaxLines,
            isFalse,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(subtitleText)
                .didExceedMaxLines,
            isFalse,
          );

          final tile = find.byKey(
            Key('home-action-icon-${label.toLowerCase()}'),
          );
          final card = find.byKey(Key('home-action-${label.toLowerCase()}'));
          final cardBounds = tester.getRect(card);
          final tileBounds = tester.getRect(tile);
          final titleBounds = tester.getRect(titleText);
          final subtitleBounds = tester.getRect(subtitleText);
          final labelsBounds = titleBounds.expandToInclude(subtitleBounds);
          expect(tileBounds.left - cardBounds.left, closeTo(16, 0.5));
          expect(cardBounds.right - labelsBounds.right, greaterThanOrEqualTo(15.5));
          expect(titleBounds.left, closeTo(subtitleBounds.left, 0.5));
          expect(titleBounds.left - tileBounds.right, closeTo(12, 0.5));
          expect(tileBounds.center.dy, closeTo(cardBounds.center.dy, 0.5));
          expect(labelsBounds.center.dy, closeTo(cardBounds.center.dy, 0.5));

          expect(tester.widget<SizedBox>(tile).child, isA<Center>());
          expect(tester.getSize(tile), const Size(32, 32));
          expect(icon.fontFamily, 'FontAwesomeSolid');
          final widget = tester.widget<Icon>(find.byIcon(icon.data));
          expect(widget.color, theme.extension<KokeColors>()!.navigationIcon);
          expect(widget.size, 22);
          expect(tester.getCenter(find.byIcon(icon.data)), tester.getCenter(tile));
        }
        expect(
          tester.takeException(),
          isNull,
          reason: '${theme.brightness} at $width px, ${scale}x',
        );
      }
    }
  });

  testWidgets('pressed Home navigation icon uses active cyan', (tester) async {
    final session = SharedSessionConnection();
    addTearDown(session.dispose);
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: HomeScreen(sharedSession: session),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      final card = find.byKey(const Key('home-action-songbook'));
      final colors = theme.extension<KokeColors>()!;
      final ink = tester.widget<InkWell>(card);
      final surface = find
          .ancestor(of: card, matching: find.byType(Material))
          .first;

      expect(tester.widget<Material>(surface).color, colors.surface);
      expect(ink.overlayColor?.resolve({WidgetState.focused}), isNotNull);
      final gesture = await tester.startGesture(tester.getCenter(card));
      await tester.pump();
      final pressed = tester.widget<Material>(surface);
      expect(pressed.color, colors.pressedSurface);
      expect(
        (pressed.shape! as RoundedRectangleBorder).side.color,
        colors.cyan,
      );
      expect(
        tester.widget<Icon>(find.byIcon(FontAwesomeIcons.bookOpen.data)).color,
        colors.cyan,
      );
      await gesture.cancel();
      await tester.pump();
      expect(tester.widget<Material>(surface).color, colors.surface);
    }
  });
}
