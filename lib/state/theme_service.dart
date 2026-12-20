import 'package:flutter/material.dart';

import '../services/local_prefs.dart';

/// Light, the design's dark theme, or the device's own; remembered here.
class ThemeService extends ChangeNotifier {
  ThemeMode? _chosen;
  ThemeMode? _companyDefault;

  /// The customer's choice, else the company's, else light.
  ThemeMode get mode => _chosen ?? _companyDefault ?? ThemeMode.light;

  void setCompanyDefault(ThemeMode? mode) {
    if (_companyDefault == mode) return;
    _companyDefault = mode;
    notifyListeners();
  }

  void restore() {
    // Older installs saved only whether dark was on.
    _chosen = ThemeMode.values.asNameMap()[LocalPrefs.themeMode] ??
        (LocalPrefs.darkTheme ? ThemeMode.dark : null);
  }

  void setMode(ThemeMode mode) {
    _chosen = mode;
    LocalPrefs.setThemeMode(mode.name);
    notifyListeners();
  }

  /// The header button: dark when the screen is light, and back.
  void toggle([Brightness? showing]) {
    final dark =
        showing == null ? this.mode == ThemeMode.dark : showing == Brightness.dark;
    setMode(dark ? ThemeMode.light : ThemeMode.dark);
  }
}

final themeService = ThemeService();
