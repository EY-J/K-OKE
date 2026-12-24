import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_ui_tokens.dart';
import 'package:koke_mobile/main.dart';

void main() {
  test('brand and interface share the Phone text theme', () {
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      final text = theme.textTheme;
      for (final style in [
        text.headlineMedium!,
        text.headlineSmall!,
        text.titleLarge!,
        text.titleMedium!,
        text.bodyMedium!,
        text.bodySmall!,
        text.labelLarge!,
        text.labelMedium!,
      ]) {
        expect(style.fontFamily, KokeType.fontFamily);
        expect(
          style.fontWeight,
          isIn([FontWeight.w400, FontWeight.w500, FontWeight.w600]),
        );
      }
      expect(text.headlineMedium!.fontSize, inInclusiveRange(26, 28));
      expect(text.titleLarge!.fontSize, inInclusiveRange(20, 22));
      expect(text.titleMedium!.fontSize, inInclusiveRange(16, 18));
      expect(text.bodyMedium!.fontSize, inInclusiveRange(15, 16));
      expect(text.labelLarge!.fontSize, inInclusiveRange(14, 16));
    }
  });

  testWidgets('brand header and rounded navigation icons fit both themes', (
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
              child: HomeScreen(sharedSession: session, onToggleTheme: () {}),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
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
        for (final (label, icon) in [
          ('songbook', Icons.auto_stories_rounded),
          ('remote', Icons.settings_remote_rounded),
          ('queue', Icons.queue_music_rounded),
          ('connection', Icons.cast_connected_rounded),
        ]) {
          final tile = find.byKey(Key('home-action-icon-tile-$label'));
          final tileWidget = tester.widget<Container>(tile);
          final tileDecoration = tileWidget.decoration! as BoxDecoration;
          expect(tester.getSize(tile), const Size(36, 36));
          expect(tileWidget.alignment, Alignment.center);
          expect(
            tileDecoration.color,
            theme.extension<KokeColors>()!.navigationTile,
          );
          expect(tileDecoration.borderRadius, BorderRadius.circular(10));
          expect(tileDecoration.border, isNull);
          expect(tileDecoration.boxShadow, isNull);
          expect(tileDecoration.gradient, isNull);
          final widget = tester.widget<Icon>(find.byIcon(icon));
          expect(widget.color, theme.extension<KokeColors>()!.navigationIcon);
          expect(widget.size, 23);
          expect(tester.getCenter(find.byIcon(icon)), tester.getCenter(tile));
        }
        expect(
          tester.takeException(),
          isNull,
          reason: '${theme.brightness} at $width px',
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
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('home-action-songbook'))),
      );
      await tester.pump();
      expect(
        tester.widget<Icon>(find.byIcon(Icons.auto_stories_rounded)).color,
        theme.extension<KokeColors>()!.cyan,
      );
      await gesture.cancel();
      await tester.pump();
    }
  });
}
