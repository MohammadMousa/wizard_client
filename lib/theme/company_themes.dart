import 'package:flutter/material.dart';

import 'brand.dart';

/// The looks a company can choose (the server stores only the key). Colours
/// follow the dashboards' set; a company that chose none keeps Wizard's own.
class CompanyTheme {
  final Color paper, card, text, muted;
  final Color ink, inkDeep, ink3, onInk, onInkMuted;
  final Color highlight, action, onAction;

  /// The theme was designed dark.
  final bool dark;

  const CompanyTheme._({
    required this.dark,
    required this.paper,
    required this.card,
    required this.text,
    required this.muted,
    required this.ink,
    required this.inkDeep,
    required this.ink3,
    required this.onInk,
    required this.onInkMuted,
    required this.highlight,
    required this.action,
    required this.onAction,
  });

  static const _all = <String, CompanyTheme>{
    'classic': CompanyTheme._(
        dark: false,
        paper: Color(0xFFEEF1F8), card: Color(0xFFFAFBFE),
        text: Color(0xFF1B2236), muted: Color(0xFF596177),
        ink: Color(0xFF14234B), inkDeep: Color(0xFF0C1733),
        ink3: Color(0xFF2B407A), onInk: Color(0xFFE3E8F5),
        onInkMuted: Color(0xFFA9B3CE), highlight: Color(0xFFE9A5B2),
        action: Color(0xFF14234B), onAction: Color(0xFFFBE3E8)),
    'ocean': CompanyTheme._(
        dark: false,
        paper: Color(0xFFE8F3F5), card: Color(0xFFFBFEFE),
        text: Color(0xFF0E2A33), muted: Color(0xFF4B6670),
        ink: Color(0xFF0B3C49), inkDeep: Color(0xFF062830),
        ink3: Color(0xFF1F6F7F), onInk: Color(0xFFE4F2F4),
        onInkMuted: Color(0xFFA5C4CB), highlight: Color(0xFF8FD3D8),
        action: Color(0xFF0E6E78), onAction: Color(0xFFFFFFFF)),
    'sand': CompanyTheme._(
        dark: false,
        paper: Color(0xFFF4EEE2), card: Color(0xFFFFFBF3),
        text: Color(0xFF2B2118), muted: Color(0xFF6A5B49),
        ink: Color(0xFF3B2A1A), inkDeep: Color(0xFF261A0F),
        ink3: Color(0xFF6B4A2B), onInk: Color(0xFFF3E9DA),
        onInkMuted: Color(0xFFC4B39B), highlight: Color(0xFFEBC08F),
        action: Color(0xFF8A4B12), onAction: Color(0xFFFFF8EC)),
    'rose': CompanyTheme._(
        dark: false,
        paper: Color(0xFFFBF0F3), card: Color(0xFFFFFBFC),
        text: Color(0xFF2A1520), muted: Color(0xFF6E4F5C),
        ink: Color(0xFF4A1230), inkDeep: Color(0xFF2E0A1E),
        ink3: Color(0xFF7A2A55), onInk: Color(0xFFF6E3EB),
        onInkMuted: Color(0xFFCDA3B6), highlight: Color(0xFFF2A6BF),
        action: Color(0xFFA02A57), onAction: Color(0xFFFFFFFF)),
    'midnight': CompanyTheme._(
        dark: true,
        paper: Color(0xFF0A1020), card: Color(0xFF131B2F),
        text: Color(0xFFE8ECF6), muted: Color(0xFFA3AEC8),
        ink: Color(0xFF060B17), inkDeep: Color(0xFF03060E),
        ink3: Color(0xFF1E2C52), onInk: Color(0xFFE8ECF6),
        onInkMuted: Color(0xFF9AA6C4), highlight: Color(0xFFE8CF7E),
        action: Color(0xFFD4AF37), onAction: Color(0xFF0A1020)),
    'forest': CompanyTheme._(
        dark: true,
        paper: Color(0xFF0D1812), card: Color(0xFF15251C),
        text: Color(0xFFE4EFE6), muted: Color(0xFFA0B5A7),
        ink: Color(0xFF07110C), inkDeep: Color(0xFF040B08),
        ink3: Color(0xFF1F4D35), onInk: Color(0xFFE4EFE6),
        onInkMuted: Color(0xFF9FB8A8), highlight: Color(0xFFA5DDB8),
        action: Color(0xFF4DB074), onAction: Color(0xFF06140C)),
  };

  /// [themeKey] is a name, optionally ending `-light` or `-dark`.
  static CompanyTheme? of(String? themeKey) => _all[themeKey?.split('-').first];

  /// The brightness a shop opens in for someone who has not chosen one.
  static ThemeMode? defaultMode(String? themeKey) {
    if (themeKey == null) return null;
    if (themeKey.endsWith('-dark')) return ThemeMode.dark;
    if (themeKey.endsWith('-light')) return ThemeMode.light;
    final theme = of(themeKey);
    if (theme == null) return null;
    return theme.dark ? ThemeMode.dark : ThemeMode.light;
  }

  /// The app's colour tokens in this theme. The brightness it was not
  /// designed for is made from its header colours.
  WizardColors colors(Brightness b) {
    final wantDark = b == Brightness.dark;
    final base = wantDark ? WizardColors.dark : WizardColors.light;
    Color mix(Color a, Color z, double t) => Color.lerp(a, z, t)!;

    final Color ground, sheet, body, soft, accent, accent2, onAccent;
    if (wantDark == dark) {
      ground = paper;
      sheet = card;
      body = text;
      soft = muted;
      accent = action;
      accent2 = dark ? highlight : ink3;
      onAccent = onAction;
    } else if (wantDark) {
      ground = inkDeep;
      sheet = mix(ink, Colors.white, .04);
      body = onInk;
      soft = onInkMuted;
      accent = accent2 = highlight;
      onAccent = inkDeep;
    } else {
      ground = mix(Colors.white, ink3, .08);
      sheet = Colors.white;
      body = inkDeep;
      soft = mix(ink3, inkDeep, .35);
      accent = accent2 = ink3;
      onAccent = Colors.white;
    }
    return WizardColors(
      ground: ground,
      sheet: sheet,
      sheet2: mix(sheet, ground, .6),
      ink: body,
      ink2: soft,
      ink3: mix(soft, sheet, .15),
      rule: mix(sheet, body, .12),
      plum: accent,
      plum2: accent2,
      onPlum: onAccent,
      saffron: highlight,
      onSaffron: inkDeep,
      good: base.good,
      goodBg: base.goodBg,
      bad: base.bad,
      badBg: base.badBg,
      topbar: wantDark ? inkDeep : ink,
      topbarInk: onInk,
      categoryHues: base.categoryHues,
      allHue: accent2,
    );
  }
}
