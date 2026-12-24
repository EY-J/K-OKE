import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/koke_skeleton.dart';
import 'package:koke_mobile/koke_theme.dart';

void main() {
  testWidgets('song and search placeholders fit supported phone sizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final (width, height) in [
      (320.0, 568.0),
      (393.0, 852.0),
      (430.0, 932.0),
      (800.0, 360.0),
    ]) {
      tester.view.physicalSize = Size(width, height);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SafeArea(
              child: ListView(
                children: const [
                  KokeSkeletonRows(count: 3),
                  KokeSkeletonRows(count: 2, kind: KokeSkeletonKind.search),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byKey(const Key('koke_skeleton_song_row')), findsNWidgets(3));
      expect(
        find.byKey(const Key('koke_skeleton_search_row')),
        findsNWidgets(2),
      );
      expect(tester.takeException(), isNull, reason: '$width x $height');
    }
  });

  testWidgets('shimmer stops safely on background and disposal', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: KokeSkeletonRows(count: 1))),
    );
    expect(find.byKey(const Key('koke_skeleton_shimmer')), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
  testWidgets('reduced motion keeps skeletons static in both themes', (
    tester,
  ) async {
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const Scaffold(body: KokeSkeletonRows(count: 2)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('koke_skeleton_shimmer')), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('startup skeleton fits narrow and landscape phones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [const Size(320, 568), const Size(800, 360)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const MaterialApp(home: KokeHomeSkeleton()));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const Key('koke_home_skeleton')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
