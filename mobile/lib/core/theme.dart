import 'package:flutter/material.dart';

/// The web app's design tokens (src/app/globals.css), light and dark.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.accent2,
    required this.glass,
    required this.glassBorder,
    required this.glow1,
    required this.glow2,
    required this.glow3,
    required this.good,
    required this.warn,
    required this.bad,
  });

  final Color bg, surface, surface2, border, text, muted, accent, accentSoft, onAccent, accent2;
  final Color glass, glassBorder, glow1, glow2, glow3, good, warn, bad;

  static const light = Palette(
    bg: Color(0xFFF7F7F5),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF1F1EE),
    border: Color(0xFFE4E4DF),
    text: Color(0xFF1C1C1A),
    muted: Color(0xFF6B6B66),
    accent: Color(0xFF3B5BDB),
    accentSoft: Color(0xFFE8EDFF),
    onAccent: Color(0xFFFFFFFF),
    accent2: Color(0xFF7048E8),
    glass: Color(0x9EFFFFFF),
    glassBorder: Color(0xBFFFFFFF),
    glow1: Color(0x424C6EF5),
    glow2: Color(0x337048E8),
    glow3: Color(0x2920C997),
    good: Color(0xFF2F9E44),
    warn: Color(0xFFE67700),
    bad: Color(0xFFC92A2A),
  );

  static const dark = Palette(
    bg: Color(0xFF111113),
    surface: Color(0xFF19191C),
    surface2: Color(0xFF222226),
    border: Color(0xFF2E2E33),
    text: Color(0xFFECECEC),
    muted: Color(0xFF9A9AA2),
    accent: Color(0xFF7C93FF),
    accentSoft: Color(0xFF232A45),
    onAccent: Color(0xFF0D1024),
    accent2: Color(0xFFB197FC),
    glass: Color(0x8C202028),
    glassBorder: Color(0x17FFFFFF),
    glow1: Color(0x384C6EF5),
    glow2: Color(0x337048E8),
    glow3: Color(0x1A20C997),
    good: Color(0xFF51CF66),
    warn: Color(0xFFFFA94D),
    bad: Color(0xFFFF6B6B),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

/// Text everywhere, and the handwritten face for greetings and page titles.
const sansFont = 'Jakarta';
const scriptFont = 'Script';

/// A handwritten heading: greetings, page titles, celebrations.
TextStyle scriptStyle(double size, Color color, {FontWeight weight = FontWeight.w700, List<Shadow>? shadows}) =>
    TextStyle(fontFamily: scriptFont, fontSize: size, fontWeight: weight, color: color, height: 1.1, letterSpacing: 0, shadows: shadows);

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: b).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.accent2,
    surface: p.surface,
    onSurface: p.text,
    error: p.bad,
    outline: p.border,
  );
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.border));
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
    fontFamily: sansFont,
    textTheme: (b == Brightness.dark ? Typography.material2021(platform: TargetPlatform.android).white : Typography.material2021(platform: TargetPlatform.android).black)
        .apply(bodyColor: p.text, displayColor: p.text, fontFamily: sansFont),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg.withValues(alpha: 0.85),
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      titleTextStyle: TextStyle(fontFamily: sansFont, color: p.text, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(fontFamily: sansFont, fontSize: 12, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? p.text : p.muted),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide(color: p.border),
      labelStyle: TextStyle(fontFamily: sansFont, color: p.text, fontWeight: FontWeight.w600, fontSize: 13),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface.withValues(alpha: 0.7),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: p.accent, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: sansFont, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.text,
      contentTextStyle: TextStyle(fontFamily: sansFont, color: p.bg, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface, showDragHandle: true),
    dividerColor: p.border,
  );
}
