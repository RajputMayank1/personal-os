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

  // Two looks, one per mode. Light is "Daylight": brushed silver behind
  // near-white cards, ink-black pills and featured tiles, and an orange
  // progress line. Dark is "Dusk": plum night, frosted glass, pink and lavender.
  static const light = Palette(
    bg: Color(0xFFD9D9D8),
    surface: Color(0xFFFAFAF9),
    surface2: Color(0xFFE6E6E4),
    border: Color(0xFFD2D2D0),
    text: Color(0xFF171817),
    muted: Color(0xFF454743),
    faint: Color(0xFF686B66),
    accent: Color(0xFF111312),
    accentSoft: Color(0xFFE2E2E0),
    onAccent: Color(0xFFF9FAF7),
    accent2: Color(0xFFD9681E),
    glass: Color(0xEBFAFAF9),
    glassBorder: Color(0xFFFFFFFF),
    glow1: Color(0x33FFFFFF),
    glow2: Color(0x1AFFFFFF),
    glow3: Color(0x14000000),
    good: Color(0xFF17663F),
    warn: Color(0xFF8A5300),
    bad: Color(0xFFA3221A),
    navFill: Color(0xE6EFEFEE),
    shadow: Color(0x33111312),
  );

  static const dark = Palette(
    bg: Color(0xFF1F1F20),
    surface: Color(0xFF242526),
    surface2: Color(0xFF2F302F),
    border: Color(0xFF3C3D3D),
    text: Color(0xFFF1F1EC),
    muted: Color(0xFFC1C2BD),
    faint: Color(0xFF8A8D87),
    accent: Color(0xFFFAFAF5),
    accentSoft: Color(0xFF2F302F),
    onAccent: Color(0xFF151615),
    accent2: Color(0xFFF0A35E),
    glass: Color(0xE0262728),
    glassBorder: Color(0x1FFFFFFF),
    glow1: Color(0x14FFFFFF),
    glow2: Color(0x0DFFFFFF),
    glow3: Color(0x33000000),
    good: Color(0xFF74D6A0),
    warn: Color(0xFFF0B860),
    bad: Color(0xFFFFA59D),
    navFill: Color(0xE01C1C1D),
    shadow: Color(0x99000000),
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
    // Tonal buttons (search, settings) sit on the silver canvas as white pills.
    secondaryContainer: b == Brightness.light ? p.surface : p.surface2,
    onSecondaryContainer: p.text,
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
      // Clear over the canvas; a tint appears once content scrolls beneath.
      backgroundColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.scrolledUnder) ? p.bg.withValues(alpha: 0.72) : p.bg.withValues(alpha: 0)),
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
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        minimumSize: const Size(0, 46),
        backgroundColor: p.surface,
        side: BorderSide(color: p.border),
        shape: const StadiumBorder(),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: p.text.withValues(alpha: 0.10)),
      backgroundColor: p.glass,
      // The picked one is a solid pill, like the filters and the sidebar.
      selectedColor: p.accent,
      showCheckmark: false,
      labelStyle: TextStyle(color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.text), fontSize: 13, fontWeight: FontWeight.w500),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.surface.withValues(alpha: 0.6)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : s.contains(WidgetState.disabled) ? p.faint : p.text),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.muted),
        side: WidgetStatePropertyAll(BorderSide(color: p.border)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : s.contains(WidgetState.disabled) ? p.faint.withValues(alpha: 0.5) : p.faint),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent.withValues(alpha: s.contains(WidgetState.disabled) ? 0.4 : 1) : p.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : p.faint.withValues(alpha: 0.45)),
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
      backgroundColor: b == Brightness.dark ? const Color(0xFF232425) : p.surface,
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
