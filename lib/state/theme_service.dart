import 'package:flutter/material.dart';

import '../services/local_prefs.dart';

/// Light, the design's dark theme, or the device's own; remembered here.
class ThemeService extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.light;
  ThemeMode get mode => _mode;

  void restore() {
    // Older installs saved only whether dark was on.
    _mode = ThemeMode.values.asNameMap()[LocalPrefs.themeMode] ??
        (LocalPrefs.darkTheme ? ThemeMode.dark : ThemeMode.light);
  }

  void setMode(ThemeMode mode) {
    _mode = mode;
    LocalPrefs.setThemeMode(mode.name);
    notifyListeners();
  }

  /// The header button: dark when the screen is light, and back.
  void toggle([Brightness? showing]) {
    final dark =
        showing == null ? _mode == ThemeMode.dark : showing == Brightness.dark;
    setMode(dark ? ThemeMode.light : ThemeMode.dark);
  }
}

final themeService = ThemeService();
