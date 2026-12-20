import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';

import '../services/local_prefs.dart';

/// Keeps a signed-in customer's app behind the phone's fingerprint or face
/// check (or its screen lock), on opening and after a while away. It guards
/// the screen on this device only; the session itself is unchanged.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock({LocalAuthentication? auth, DateTime Function()? clock})
      : _auth = auth ?? LocalAuthentication(),
        _now = clock ?? DateTime.now;

  final LocalAuthentication _auth;
  final DateTime Function() _now;

  /// Shorter trips away (a payment page, a photo) do not lock again.
  static const grace = Duration(minutes: 1);

  bool supported = false;
  bool _locked = false;
  bool _asking = false;
  DateTime? _leftAt;

  bool get enabled => LocalPrefs.biometricLock;
  bool get locked => _locked;

  Future<void> init() async {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        supported = await _auth.isDeviceSupported();
      } catch (_) {}
      WidgetsBinding.instance.addObserver(this);
    }
    _locked = enabled && LocalPrefs.authToken != null;
    notifyListeners();
  }

  Future<bool> _check(String reason) async {
    if (_asking) return false;
    _asking = true;
    try {
      return await _auth.authenticate(
          localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false; // cancelled, locked out, or no screen lock any more
    } finally {
      _asking = false;
    }
  }

  /// Turning it on or off takes the same check as opening the app.
  Future<bool> setEnabled(bool value, String reason) async {
    if (!await _check(reason)) return false;
    await LocalPrefs.setBiometricLock(value);
    notifyListeners();
    return true;
  }

  Future<void> unlock(String reason) async {
    if (!await _check(reason)) return;
    _locked = false;
    _leftAt = null;
    notifyListeners();
  }

  /// The session ended: the lock belonged to that account.
  Future<void> clear() async {
    _locked = false;
    await LocalPrefs.setBiometricLock(false);
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _leftAt ??= _now();
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (enabled &&
          LocalPrefs.authToken != null &&
          left != null &&
          _now().difference(left) >= grace) {
        _locked = true;
        notifyListeners();
      }
    }
  }
}

final appLock = AppLock();
