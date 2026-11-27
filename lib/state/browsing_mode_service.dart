import 'package:flutter/material.dart';

/// The app's operating modes. Only [normal] is reachable in the current
/// phases: nothing sets another mode. [shopping] (in-store scan and pay) is
/// kept for a later phase.
enum BrowsingMode { normal, shopping }

/// Holds the current mode. The router reads it directly (it gets no
/// BuildContext); widgets watch it through Provider.
class BrowsingModeService extends ChangeNotifier {
  BrowsingMode _mode;
  BrowsingModeService(this._mode);

  BrowsingMode get mode => _mode;

  void setMode(BrowsingMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
  }
}

final browsingModeService = BrowsingModeService(BrowsingMode.normal);
