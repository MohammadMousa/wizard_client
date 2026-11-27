import 'package:flutter/material.dart';

import '../services/local_prefs.dart';

/// Light or the design's dark theme, remembered on this device.
class ThemeService extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.light;
  ThemeMode get mode => _mode;

  void restore() {
    _mode = LocalPrefs.darkTheme ? ThemeMode.dark : ThemeMode.light;
  }

  void toggle() {
    _mode = _mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    LocalPrefs.setDarkTheme(_mode == ThemeMode.dark);
    notifyListeners();
  }
}

final themeService = ThemeService();
