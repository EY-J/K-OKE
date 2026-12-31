import 'package:material_ui/material_ui.dart';

/// Shared phone typography and four-point spacing scale.
abstract final class KokeSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
}

/// Shared geometry for the Home navigation cards and their loading placeholders.
abstract final class KokeHomeCard {
  static const radius = KokeSpace.lg;
  static const tileSize = 32.0;
  static const labelGap = 2.0;

  static TextStyle get _title => KokeType.textTheme.labelLarge!;
  static TextStyle get _subtitle => KokeType.textTheme.bodySmall!;

  static bool prefersSingleColumn(TextScaler scaler) =>
      scaler.scale(_title.fontSize!) >= 24;


  static double subtitleHeight(TextScaler scaler, int lines) =>
      scaler.scale(_subtitle.fontSize!) * _subtitle.height! * lines;

  static double height(TextScaler scaler) {
    final titleHeight = scaler.scale(_title.fontSize!) * _title.height!;
    final subtitleLines = prefersSingleColumn(scaler) ? 1 : 2;
    return (KokeSpace.md * 2 +
            titleHeight +
            labelGap +
            subtitleHeight(scaler, subtitleLines) +
            scaler.scale(KokeSpace.xs))
        .ceilToDouble()
        .clamp(84.0, double.infinity)
        .toDouble();
  }
}

abstract final class KokeType {
  static const fontFamily = 'Kanit';
  static const fontFamilyFallback = ['Roboto'];
  static const numericWeight = FontWeight.w600;

  static const textTheme = TextTheme(
    headlineLarge: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: .15,
    ),
    headlineMedium: TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: .15,
    ),
    headlineSmall: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: .15,
    ),
    titleLarge: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: .15,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: .15,
    ),
    titleSmall: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.4,
      letterSpacing: .15,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: .15,
    ),
    bodyMedium: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: .15,
    ),
    bodySmall: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.4,
      letterSpacing: .15,
    ),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: .15,
    ),
    labelMedium: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.3,
      letterSpacing: .15,
    ),
    labelSmall: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.35,
      letterSpacing: .15,
    ),
  );

  /// Keep the action bar readable with larger Android font settings.
  static double toolbarHeight(BuildContext context) {
    final title = Theme.of(context).textTheme.headlineMedium;
    final scaled = MediaQuery.textScalerOf(context)
        .scale(title?.fontSize ?? 26);
    return (scaled * (title?.height ?? 1.25) + 16)
        .clamp(kToolbarHeight, double.infinity)
        .toDouble();
  }
}
