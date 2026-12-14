import 'package:flutter/material.dart';

/// Design tokens, light and dark (mobile/docs: SelfStacker Flutter UI spec).
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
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
    required this.navFill,
    required this.shadow,
  });

  final Color bg, surface, surface2, border, text, muted, faint, accent, accentSoft, onAccent, accent2;
  final Color glass, glassBorder, glow1, glow2, glow3, good, warn, bad, navFill, shadow;

  // Two looks, one per mode. Light is "Daylight": a calm, warm off-white
  // planner with white glass, ink-black pills and an orange progress line.
  // Dark is "Dusk": plum night, frosted glass, pink and lavender light.
  static const light = Palette(
    bg: Color(0xFFEFEDEA),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF4F2EF),
    border: Color(0xFFE2DED8),
    text: Color(0xFF1C1B1F),
    muted: Color(0xFF66625D),
    faint: Color(0xFF99948E),
    accent: Color(0xFF1C1B1F),
    accentSoft: Color(0xFFE6E3DE),
    onAccent: Color(0xFFFFFFFF),
    accent2: Color(0xFFE8792F),
    glass: Color(0xC7FFFFFF),
    glassBorder: Color(0xF2FFFFFF),
    glow1: Color(0x26FFFFFF),
    glow2: Color(0x14E8792F),
    glow3: Color(0x1A9A8F84),
    good: Color(0xFF2F8F5B),
    warn: Color(0xFFC26A12),
    bad: Color(0xFFD1373F),
    navFill: Color(0xD9F7F6F4),
    shadow: Color(0x141C1B1F),
  );

  static const dark = Palette(
    bg: Color(0xFF140E1A),
    surface: Color(0xFF221A2B),
    surface2: Color(0xFF2C2337),
    border: Color(0xFF3B3047),
    text: Color(0xFFF7F0FA),
    muted: Color(0xFFBBAFC6),
    faint: Color(0xFF82768D),
    accent: Color(0xFFF2A7CB),
    accentSoft: Color(0xFF3A2238),
    onAccent: Color(0xFF241028),
    accent2: Color(0xFFB9A2F7),
    glass: Color(0x8F2A2034),
    glassBorder: Color(0x26FFFFFF),
    glow1: Color(0x70B0408A),
    glow2: Color(0x5C6E44C8),
    glow3: Color(0x42E07AA8),
    good: Color(0xFF7FE0C3),
    warn: Color(0xFFFFC978),
    bad: Color(0xFFFF8FA3),
    navFill: Color(0xD01A1222),
    shadow: Color(0x73000000),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

/// The three voices of the app's type:
/// - Roboto (the system face) for everything you read and tap;
/// - a calligraphy script for one or two warm moments a screen (the greeting,
///   a welcome), never for numbers or controls;
/// - an editorial serif for reflective lines (insights, summaries).
class AppType {
  AppType._();
  static const scriptFamily = 'DancingScript';
  static const serifFamily = 'Fraunces';

  static TextStyle script({double size = 30, Color? color}) => TextStyle(
        fontFamily: scriptFamily,
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
        color: color,
      );

  /// A bigger calligraphy heading with an optional glow (rewards, the day summary, Lantern Lift).
  static TextStyle scriptHeading(double size, Color color, {FontWeight weight = FontWeight.w700, List<Shadow>? shadows}) => TextStyle(
        fontFamily: scriptFamily,
        fontSize: size,
        height: 1.1,
        fontWeight: weight,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
        color: color,
        shadows: shadows,
      );

  static TextStyle serif({double size = 20, Color? color, FontWeight weight = FontWeight.w600, bool italic = false}) => TextStyle(
        fontFamily: serifFamily,
        fontSize: size,
        height: 1.25,
        letterSpacing: -0.3,
        fontWeight: weight,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        fontVariations: [FontVariation('wght', weight.value.toDouble()), const FontVariation('opsz', 24), const FontVariation('SOFT', 50)],
        color: color,
      );

  /// Uppercase section labels ("YOUR SPACES").
  static TextStyle kicker(Color color) => TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8);

  /// Figures that line up: amounts, streaks, percentages and times.
  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle metric({double size = 20, Color? color}) =>
      TextStyle(fontSize: size, fontWeight: FontWeight.w700, letterSpacing: -0.4, fontFeatures: tabular, color: color);
}

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: b).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.accent2,
    surface: p.surface,
    onSurface: p.text,
    onSurfaceVariant: p.muted,
    error: p.bad,
    outline: p.border,
    outlineVariant: p.border,
  );
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.border));
  final base = b == Brightness.dark ? Typography.material2021(platform: TargetPlatform.android).white : Typography.material2021(platform: TargetPlatform.android).black;
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
    textTheme: base.apply(bodyColor: p.text, displayColor: p.text),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg.withValues(alpha: 0.85),
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      titleTextStyle: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: p.text.withValues(alpha: 0.10)),
      backgroundColor: p.glass,
      selectedColor: p.accent.withValues(alpha: 0.16),
      labelStyle: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w500),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: p.accent.withValues(alpha: 0.14),
      indicatorShape: const StadiumBorder(),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.accent : p.muted, size: 24)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(fontSize: 12, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? p.text : p.muted),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.text,
      contentTextStyle: TextStyle(color: p.bg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: b == Brightness.dark ? const Color(0xFF1D1525) : p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleSize: const Size(36, 4),
      dragHandleColor: p.text.withValues(alpha: 0.18),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dividerColor: p.border,
    dividerTheme: DividerThemeData(color: p.text.withValues(alpha: 0.08), thickness: 1, space: 1),
  );
}
