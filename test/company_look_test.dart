import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wizard_client/theme/company_themes.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  const keys = ['classic', 'midnight', 'ocean', 'forest', 'sand', 'rose'];

  test('every theme stays readable, light and dark', () {
    for (final key in keys) {
      for (final b in Brightness.values) {
        final c = CompanyTheme.of(key)!.colors(b);
        final pairs = {
          'text': (c.ink, c.sheet),
          'muted text': (c.ink2, c.sheet),
          'small grey text': (c.ink3, c.sheet),
          'button': (c.onPlum, c.plum),
          'header': (c.topbarInk, c.topbar),
          'header subtitle': (c.headMuted, c.topbar),
          'highlight button': (c.onSaffron, c.saffron),
        };
        pairs.forEach((what, p) => expect(contrast(p.$1, p.$2),
            greaterThan(what == 'small grey text' ? 3.0 : 4.0),
            reason: '$key ${b.name}: $what'));
      }
    }
  });

  test('key suffix and unknown keys', () {
    expect(CompanyTheme.of('ocean-dark'), same(CompanyTheme.of('ocean')));
    expect(CompanyTheme.of(null), isNull);
    expect(CompanyTheme.of('nope'), isNull);
    expect(CompanyTheme.defaultMode('ocean-dark'), ThemeMode.dark);
    expect(CompanyTheme.defaultMode('midnight'), ThemeMode.dark);
    expect(CompanyTheme.defaultMode('sand'), ThemeMode.light);
    expect(CompanyTheme.defaultMode(null), isNull);
  });
}
