import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'koke_ui_tokens.dart';

/// Semantic colors shared by every phone screen.
@immutable
class KokeColors extends ThemeExtension<KokeColors> {
  const KokeColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.elevated,
    required this.border,
    required this.text,
    required this.muted,
    required this.cyan,
    required this.primaryAction,
    required this.highlight,
    required this.active,
    required this.error,
    required this.errorText,
    required this.selected,
    required this.badge,
    required this.songNumber,
    required this.onAccent,
    required this.connected,
    required this.neutral,
    required this.navigationTile,
    required this.navigationIcon,
    required this.letterFilterTile,
    required this.letterFilterBorder,
    required this.letterFilterIcon,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color elevated;
  final Color border;
  final Color text;
  final Color muted;
  final Color cyan;
  final Color primaryAction;
  final Color highlight;
  final Color active;
  final Color error;
  final Color errorText;
  final Color selected;
  final Color badge;
  final Color songNumber;
  final Color onAccent;
  final Color connected;
  final Color neutral;
  final Color navigationTile;
  final Color navigationIcon;
  final Color letterFilterTile;
  final Color letterFilterBorder;
  final Color letterFilterIcon;
  bool get _lightSurface => background.computeLuminance() > 0.5;
  Color get pressedSurface =>
      _lightSurface ? const Color(0xFFD7E6F5) : surfaceAlt;
  Color get remoteSecondaryIcon => _lightSurface ? text : highlight;
  Color get stopSurface =>
      _lightSurface ? const Color(0xFFFBEAEC) : const Color(0xFF482B38);
  Color get stopPressedSurface =>
      _lightSurface ? const Color(0xFFF5D8DC) : const Color(0xFF58323F);
  Color get stopBorder =>
      _lightSurface ? const Color(0xFFD85A63) : const Color(0xFFB94F61);
  Color get stopForeground =>
      _lightSurface ? const Color(0xFFC74350) : const Color(0xFFFF737D);
  Color get stopDisabledSurface =>
      _lightSurface ? const Color(0xFFF1F0F2) : const Color(0xFF30323C);
  Color get stopDisabledBorder =>
      _lightSurface ? const Color(0xFFDDC9CC) : const Color(0xFF59444B);
  Color get stopDisabledForeground =>
      _lightSurface ? const Color(0xFFA8959A) : const Color(0xFF8C7C88);

  static const dark = KokeColors(
    background: Color(0xFF111D30),
    surface: Color(0xFF1B2B43),
    surfaceAlt: Color(0xFF29405C),
    elevated: Color(0xFF1B2B43),
    border: Color(0xFF34465E),
    text: Color(0xFFF1F5FA),
    muted: Color(0xFFAABBD0),
    cyan: Color(0xFF67B9D8),
    primaryAction: Color(0xFF67B9D8),
    highlight: Color(0xFF67B9D8),
    active: Color(0xFF67B9D8),
    error: Color(0xFFFF737D),
    errorText: Color(0xFFFF737D),
    selected: Color(0xFF29405C),
    badge: Color(0xFF29405C),
    songNumber: Color(0xFF67B9D8),
    onAccent: Color(0xFF111D30),
    connected: Color(0xFF48C6A5),
    neutral: Color(0xFFAABBD0),
    navigationTile: Color(0xFF29405C),
    navigationIcon: Color(0xFF67B9D8),
    letterFilterTile: Color(0xFF29405C),
    letterFilterBorder: Color(0xFF34465E),
    letterFilterIcon: Color(0xFF67B9D8),
  );

  static const light = KokeColors(
    background: Color(0xFFF5F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEAF0F7),
    elevated: Color(0xFFFFFFFF),
    border: Color(0xFFD4DEEA),
    text: Color(0xFF172B4D),
    muted: Color(0xFF60738A),
    cyan: Color(0xFF1769AA),
    primaryAction: Color(0xFF1769AA),
    highlight: Color(0xFF1769AA),
    active: Color(0xFF1769AA),
    error: Color(0xFFD85A63),
    errorText: Color(0xFFB03944),
    selected: Color(0xFF1769AA),
    badge: Color(0xFFE5EEF8),
    songNumber: Color(0xFF1769AA),
    onAccent: Color(0xFFFFFFFF),
    connected: Color(0xFF1E9A7A),
    neutral: Color(0xFF60738A),
    navigationTile: Color(0xFFE5EEF8),
    navigationIcon: Color(0xFF1769AA),
    letterFilterTile: Color(0xFFEAF0F7),
    letterFilterBorder: Color(0xFFD4DEEA),
    letterFilterIcon: Color(0xFF1769AA),
  );
  static KokeColors of(BuildContext context) =>
      Theme.of(context).extension<KokeColors>() ?? dark;

  @override
  KokeColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? elevated,
    Color? border,
    Color? text,
    Color? muted,
    Color? cyan,
    Color? primaryAction,
    Color? highlight,
    Color? active,
    Color? error,
    Color? errorText,
    Color? selected,
    Color? badge,
    Color? songNumber,
    Color? onAccent,
    Color? connected,
    Color? neutral,
    Color? navigationTile,
    Color? navigationIcon,
    Color? letterFilterTile,
    Color? letterFilterBorder,
    Color? letterFilterIcon,
  }) => KokeColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    elevated: elevated ?? this.elevated,
    border: border ?? this.border,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    cyan: cyan ?? this.cyan,
    primaryAction: primaryAction ?? this.primaryAction,
    highlight: highlight ?? this.highlight,
    active: active ?? this.active,
    error: error ?? this.error,
    errorText: errorText ?? this.errorText,
    selected: selected ?? this.selected,
    badge: badge ?? this.badge,
    songNumber: songNumber ?? this.songNumber,
    onAccent: onAccent ?? this.onAccent,
    connected: connected ?? this.connected,
    neutral: neutral ?? this.neutral,
    navigationTile: navigationTile ?? this.navigationTile,
    navigationIcon: navigationIcon ?? this.navigationIcon,
    letterFilterTile: letterFilterTile ?? this.letterFilterTile,
    letterFilterBorder: letterFilterBorder ?? this.letterFilterBorder,
    letterFilterIcon: letterFilterIcon ?? this.letterFilterIcon,
  );

  @override
  KokeColors lerp(ThemeExtension<KokeColors>? other, double t) {
    if (other is! KokeColors) return this;
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return KokeColors(
      background: blend(background, other.background),
      surface: blend(surface, other.surface),
      surfaceAlt: blend(surfaceAlt, other.surfaceAlt),
      elevated: blend(elevated, other.elevated),
      border: blend(border, other.border),
      text: blend(text, other.text),
      muted: blend(muted, other.muted),
      cyan: blend(cyan, other.cyan),
      primaryAction: blend(primaryAction, other.primaryAction),
      highlight: blend(highlight, other.highlight),
      active: blend(active, other.active),
      error: blend(error, other.error),
      errorText: blend(errorText, other.errorText),
      selected: blend(selected, other.selected),
      badge: blend(badge, other.badge),
      songNumber: blend(songNumber, other.songNumber),
      onAccent: blend(onAccent, other.onAccent),
      connected: blend(connected, other.connected),
      neutral: blend(neutral, other.neutral),
      navigationTile: blend(navigationTile, other.navigationTile),
      navigationIcon: blend(navigationIcon, other.navigationIcon),
      letterFilterTile: blend(letterFilterTile, other.letterFilterTile),
      letterFilterBorder: blend(letterFilterBorder, other.letterFilterBorder),
      letterFilterIcon: blend(letterFilterIcon, other.letterFilterIcon),
    );
  }
}

/// Interaction colors for Material buttons and custom InkWell actions.
abstract final class KokeButtonFeedback {
  static const transition = Duration(milliseconds: 150);
  static const _pressedOpacity = .12;
  static const _hoverOpacity = .08;
  static const _focusOpacity = .24;

  static WidgetStateProperty<Color?> overlay(Color color) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.transparent;
        if (states.contains(WidgetState.pressed)) {
          return color.withValues(alpha: _pressedOpacity);
        }
        if (states.contains(WidgetState.focused)) {
          return color.withValues(alpha: _focusOpacity);
        }
        if (states.contains(WidgetState.hovered)) {
          return color.withValues(alpha: _hoverOpacity);
        }
        return null;
      });

  static ButtonStyle style(ButtonStyle base, Color accent) => base.copyWith(
    animationDuration: transition,
    splashFactory: InkRipple.splashFactory,
    overlayColor: overlay(accent),
  );
}

abstract final class KokeThemes {
  static final dark = _create(KokeColors.dark, Brightness.dark);
  static final light = _create(KokeColors.light, Brightness.light);

  static ThemeData _create(KokeColors colors, Brightness brightness) {
    final generatedScheme =
        ColorScheme.fromSeed(
          seedColor: colors.cyan,
          brightness: brightness,
        ).copyWith(
          primary: colors.primaryAction,
          onPrimary: colors.onAccent,
          secondary: colors.highlight,
          onSecondary: colors.onAccent,
          error: colors.error,
          surface: colors.surface,
          onSurface: colors.text,
          outline: colors.border,
        );
    final scheme = brightness == Brightness.light
        ? generatedScheme.copyWith(
            primaryContainer: colors.surfaceAlt,
            onPrimaryContainer: colors.text,
            secondaryContainer: colors.surfaceAlt,
            onSecondaryContainer: colors.text,
            surfaceContainerLowest: colors.surface,
            surfaceContainerLow: colors.surface,
            surfaceContainer: colors.surfaceAlt,
            surfaceContainerHigh: colors.surfaceAlt,
            surfaceContainerHighest: colors.surfaceAlt,
            onSurfaceVariant: colors.muted,
            outlineVariant: colors.border,
          )
        : generatedScheme;
    final typography = KokeType.textTheme.apply(
      fontFamily: KokeType.fontFamily,
      bodyColor: colors.text,
      displayColor: colors.text,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: KokeType.fontFamily,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      splashFactory: InkRipple.splashFactory,
      splashColor: colors.cyan.withValues(
        alpha: KokeButtonFeedback._pressedOpacity,
      ),
      highlightColor: colors.cyan.withValues(
        alpha: KokeButtonFeedback._hoverOpacity,
      ),
      hoverColor: colors.cyan.withValues(
        alpha: KokeButtonFeedback._hoverOpacity,
      ),
      focusColor: colors.cyan.withValues(
        alpha: KokeButtonFeedback._focusOpacity,
      ),
      extensions: [colors],
      bottomSheetTheme: brightness == Brightness.light
          ? BottomSheetThemeData(
              backgroundColor: colors.surface,
              modalBackgroundColor: colors.surface,
            )
          : null,
      progressIndicatorTheme: brightness == Brightness.light
          ? ProgressIndicatorThemeData(
              color: colors.cyan,
              linearTrackColor: colors.surfaceAlt,
            )
          : null,
      textTheme: typography.copyWith(
        bodySmall: typography.bodySmall?.copyWith(color: colors.muted),
      ),
      appBarTheme: AppBarTheme(titleTextStyle: typography.headlineMedium),
      tabBarTheme: TabBarThemeData(
        labelStyle: typography.labelMedium,
        unselectedLabelStyle: typography.labelMedium,
      ),
      iconTheme: IconThemeData(color: colors.text),
      iconButtonTheme: IconButtonThemeData(
        style: KokeButtonFeedback.style(
          IconButton.styleFrom(minimumSize: const Size(48, 48)),
          colors.cyan,
        ),
      ),
      dividerColor: colors.border,
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        titleTextStyle: typography.headlineSmall,
        contentTextStyle: typography.bodyMedium?.copyWith(color: colors.muted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceAlt,
        hintStyle: TextStyle(color: colors.muted),
        prefixIconColor: colors.cyan,
        suffixIconColor: colors.cyan,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: KokeButtonFeedback.style(
          FilledButton.styleFrom(
            backgroundColor: colors.primaryAction,
            foregroundColor: colors.onAccent,
            disabledBackgroundColor: brightness == Brightness.light
                ? colors.surfaceAlt
                : null,
            disabledForegroundColor: brightness == Brightness.light
                ? colors.muted
                : null,
          ),
          colors.onAccent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: KokeButtonFeedback.style(
          OutlinedButton.styleFrom(
            foregroundColor: colors.cyan,
            side: BorderSide(color: colors.border),
          ),
          colors.cyan,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: KokeButtonFeedback.style(
          TextButton.styleFrom(foregroundColor: colors.cyan),
          colors.cyan,
        ),
      ),
    );
  }
}

/// Uses the existing sqflite dependency, in a separate tiny preferences DB.
/// This never opens or migrates the song catalog and contains no credentials.
abstract class KokeThemePreferenceStore {
  Future<ThemeMode> read();
  Future<void> write(ThemeMode mode);
  Future<void> close();
}

class SqliteKokeThemePreferenceStore implements KokeThemePreferenceStore {
  SqliteKokeThemePreferenceStore._(this._db);

  final Database _db;

  static Future<SqliteKokeThemePreferenceStore> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath =
        path ??
        '${await selectedFactory.getDatabasesPath()}/koke_theme_preferences.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async => db.execute(
          'CREATE TABLE preference (name TEXT PRIMARY KEY, value TEXT NOT NULL)',
        ),
      ),
    );
    return SqliteKokeThemePreferenceStore._(db);
  }

  @override
  Future<ThemeMode> read() async {
    final rows = await _db.query(
      'preference',
      columns: ['value'],
      where: 'name = ?',
      whereArgs: ['theme'],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['value'] == 'light'
        ? ThemeMode.light
        : ThemeMode.dark;
  }

  @override
  Future<void> write(ThemeMode mode) async {
    await _db.insert('preference', {
      'name': 'theme',
      'value': mode == ThemeMode.light ? 'light' : 'dark',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> close() => _db.close();
}
