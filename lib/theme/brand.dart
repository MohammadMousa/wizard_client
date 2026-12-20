import 'package:flutter/material.dart';

/// The Wizard identity, shared with the till and the back office: plum ink, a saffron spark and a lilac ground.
/// Everything in the UI derives from these tokens, so changing the look is a
/// change in this file.
@immutable
class WizardColors extends ThemeExtension<WizardColors> {
  final Color ground, sheet, sheet2;
  final Color ink, ink2, ink3, rule;
  final Color plum, plum2, onPlum, saffron, onSaffron;
  final Color good, goodBg, bad, badBg;
  final Color topbar, topbarInk;

  /// One hue per category, in rail order (it repeats after the last).
  final List<Color> categoryHues;

  /// The hue of "All" and of products without a category.
  final Color allHue;

  const WizardColors({
    required this.ground,
    required this.sheet,
    required this.sheet2,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.rule,
    required this.plum,
    required this.plum2,
    required this.onPlum,
    required this.saffron,
    required this.onSaffron,
    required this.good,
    required this.goodBg,
    required this.bad,
    required this.badBg,
    required this.topbar,
    required this.topbarInk,
    required this.categoryHues,
    required this.allHue,
  });

  static const light = WizardColors(
    ground: Color(0xFFEDEAF4),
    sheet: Color(0xFFFFFFFF),
    sheet2: Color(0xFFF7F5FB),
    ink: Color(0xFF24172F),
    ink2: Color(0xFF5E5470),
    // A step darker than the mockup so small grey text stays readable.
    ink3: Color(0xFF766D86),
    rule: Color(0xFFE4DFEE),
    plum: Color(0xFF3B1F5E),
    plum2: Color(0xFF5A3590),
    onPlum: Color(0xFFFFFFFF),
    saffron: Color(0xFFF4A62A),
    onSaffron: Color(0xFF2A1646),
    good: Color(0xFF16794F),
    goodBg: Color(0xFFDDF2E7),
    bad: Color(0xFFB3342F),
    badBg: Color(0xFFFBE3E1),
    topbar: Color(0xFF2A1646),
    topbarInk: Color(0xFFE9E2F5),
    categoryHues: [
      Color(0xFF2F7DB5),
      Color(0xFFC9811A),
      Color(0xFF8A3FA8),
      Color(0xFFC2455F),
      Color(0xFF3E8F5A),
      Color(0xFF14807E),
    ],
    allHue: Color(0xFF5A3590),
  );

  static const dark = WizardColors(
    ground: Color(0xFF150C20),
    sheet: Color(0xFF1E1230),
    sheet2: Color(0xFF251839),
    ink: Color(0xFFF1EBFA),
    ink2: Color(0xFFBDB1D1),
    ink3: Color(0xFF9C90B4),
    rule: Color(0xFF33244B),
    plum: Color(0xFFB79BEA),
    plum2: Color(0xFFC9B3F2),
    onPlum: Color(0xFF1E1230),
    saffron: Color(0xFFF4A62A),
    onSaffron: Color(0xFF2A1646),
    good: Color(0xFF5FD39B),
    goodBg: Color(0xFF12392A),
    bad: Color(0xFFFF8A84),
    badBg: Color(0xFF43191A),
    topbar: Color(0xFF0E0617),
    topbarInk: Color(0xFFE9E2F5),
    categoryHues: [
      Color(0xFF59A7DB),
      Color(0xFFE3A24A),
      Color(0xFFC27BDB),
      Color(0xFFE8758B),
      Color(0xFF6CC48A),
      Color(0xFF4FC3C0),
    ],
    allHue: Color(0xFF9A78D0),
  );

  /// Falls back to the light tokens (widget tests build a bare theme).
  static WizardColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<WizardColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  /// Secondary text on the header.
  Color get headMuted => Color.lerp(topbarInk, topbar, .18)!;

  @override
  WizardColors copyWith() => this;

  @override
  WizardColors lerp(ThemeExtension<WizardColors>? other, double t) =>
      other is WizardColors && t >= 0.5 ? other : this;
}

class Brand {
  /// The search box on the plum header: white, or deep plum in dark.
  static Color searchFill(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF2A1B42)
          : Colors.white;
  static Color searchInk(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFF1EBFA)
          : const Color(0xFF24172F);

  /// Status colors for places that need constants.
  static const Color good = Color(0xFF16794F);
  static const Color goodBg = Color(0xFFDDF2E7);
  static const Color bad = Color(0xFFB3342F);
  static const Color badBg = Color(0xFFFBE3E1);

  /// Waiting or unpaid.
  static const Color warn = Color(0xFF8A5A00);
  static const Color warnBg = Color(0xFFFDEFCF);

  static const String uiFont = 'Instrument Sans';
  static const String displayFont = 'Bricolage Grotesque';
  static const String arabicFont = 'IBM Plex Sans Arabic';

  /// Only the Saudi Riyal sign (U+20C1), which no system font is sure to
  /// have; it comes after the text fonts so it is used for that sign alone.
  static const String riyalFont = 'Saudi Riyal';

  /// Names, titles and money: the display face with even-width digits.
  static TextStyle display(BuildContext context,
      {double size = 15,
      FontWeight weight = FontWeight.w700,
      Color? color,
      double? height}) {
    final arabic = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
    return TextStyle(
      fontFamily: arabic ? arabicFont : displayFont,
      fontFamilyFallback: const [arabicFont, uiFont, riyalFont],
      fontSize: size,
      fontWeight: weight,
      color: color ?? WizardColors.of(context).ink,
      height: height,
      letterSpacing: arabic ? 0 : -0.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ColorScheme scheme(Brightness b, [WizardColors? colors]) {
    final dark = b == Brightness.dark;
    final c = colors ?? (dark ? WizardColors.dark : WizardColors.light);
    Color tint(Color over) => Color.lerp(c.sheet, over, dark ? .28 : .16)!;
    return ColorScheme.fromSeed(
            seedColor: colors?.plum ?? WizardColors.light.plum2, brightness: b)
        .copyWith(
      primary: c.plum,
      onPrimary: c.onPlum,
      primaryContainer: colors != null
          ? tint(c.plum)
          : (dark ? const Color(0xFF3F2A63) : const Color(0xFFE8DEF8)),
      onPrimaryContainer: c.ink,
      secondary: c.saffron,
      onSecondary: c.onSaffron,
      secondaryContainer: colors != null
          ? tint(c.saffron)
          : (dark ? const Color(0xFF4A3300) : const Color(0xFFFFEFC7)),
      onSecondaryContainer: colors != null
          ? c.ink
          : (dark ? const Color(0xFFFFE2A3) : const Color(0xFF3D2A00)),
      surface: c.sheet,
      onSurface: c.ink,
      onSurfaceVariant: c.ink2,
      surfaceContainerLowest: c.sheet,
      surfaceContainerLow: c.sheet,
      surfaceContainer: c.sheet2,
      surfaceContainerHigh: c.sheet2,
      surfaceContainerHighest: c.sheet2,
      outline: c.ink3,
      outlineVariant: c.rule,
      error: c.bad,
      errorContainer: c.badBg,
    );
  }
}

/// [colors] is a company's own look; null is Wizard's.
ThemeData buildBrandTheme(Brightness brightness,
    {bool arabic = false, WizardColors? colors}) {
  final scheme = Brand.scheme(brightness, colors);
  final c = colors ??
      (brightness == Brightness.dark ? WizardColors.dark : WizardColors.light);
  RoundedRectangleBorder round(double r, [BorderSide side = BorderSide.none]) =>
      RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r), side: side);
  OutlineInputBorder soft(Color color, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: w),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.ground,
    appBarTheme: AppBarTheme(
      backgroundColor: c.topbar,
      foregroundColor: c.topbarInk,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: c.sheet,
      surfaceTintColor: Colors.transparent,
      shape: round(16, BorderSide(color: c.rule)),
    ),
    dividerTheme: DividerThemeData(color: c.rule, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.sheet2,
      border: soft(c.rule),
      enabledBorder: soft(c.rule),
      focusedBorder: soft(c.saffron, 2),
      errorBorder: soft(c.bad),
      focusedErrorBorder: soft(c.bad, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: round(12)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          shape: round(12), side: BorderSide(color: c.rule)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.sheet,
      surfaceTintColor: Colors.transparent,
      shape: round(26),
    ),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sheet, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: TextStyle(
          color: c.sheet,
          fontFamily: arabic ? Brand.arabicFont : Brand.uiFont,
          fontWeight: FontWeight.w500),
      actionTextColor: c.saffron,
    ),
    fontFamily: arabic ? Brand.arabicFont : Brand.uiFont,
    fontFamilyFallback: const [
      Brand.arabicFont,
      Brand.uiFont,
      Brand.riyalFont,
    ],
  );
}
