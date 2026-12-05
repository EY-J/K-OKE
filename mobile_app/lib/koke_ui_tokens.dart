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

abstract final class KokeType {
  static const wordmark = TextStyle(
    fontFamily: 'Sora',
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: .35,
    height: 1.2,
  );
  static const section = TextStyle(
    fontFamily: 'Inter',
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const category = TextStyle(
    fontFamily: 'Inter',
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const categoryDescription = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12.5,
    height: 1.35,
  );
  static const songTitle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
  static const artist = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12.5,
    height: 1.35,
  );
  static const songNumber = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const actionTitle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const actionSubtitle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11.5,
    height: 1.3,
  );
  static const button = TextStyle(
    fontFamily: 'Inter',
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const secondary = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11.5,
    height: 1.35,
  );
}
