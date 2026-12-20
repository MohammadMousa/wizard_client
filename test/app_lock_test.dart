import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/app_lock.dart';

class _Auth extends Fake implements LocalAuthentication {
  bool pass = true;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate(
          {required String localizedReason,
          Iterable<dynamic> authMessages = const [],
          bool biometricOnly = false,
          bool sensitiveTransaction = true,
          bool persistAcrossBackgrounding = false}) async =>
      pass;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(AppLock, _Auth, void Function(Duration))> make(
      Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    await LocalPrefs.init();
    final auth = _Auth();
    var now = DateTime(2026);
    final lock = AppLock(auth: auth, clock: () => now);
    await lock.init();
    return (lock, auth, (Duration d) => now = now.add(d));
  }

  test('turning it on needs the check to pass', () async {
    final (lock, auth, _) = await make({});
    auth.pass = false;
    expect(await lock.setEnabled(true, 'r'), isFalse);
    expect(lock.enabled, isFalse);
    auth.pass = true;
    expect(await lock.setEnabled(true, 'r'), isTrue);
    expect(lock.enabled, isTrue);
  });

  test('locks on opening and after a while away, not after a short trip',
      () async {
    final (lock, auth, pass) = await make({});
    await lock.setEnabled(true, 'r');
    expect(lock.locked, isFalse);
    // No stored session: nothing to guard.
    lock.didChangeAppLifecycleState(AppLifecycleState.paused);
    pass(const Duration(hours: 1));
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(lock.locked, isFalse);

    await LocalPrefs.setAuthToken('t');
    for (final (away, locks) in [(10, false), (90, true)]) {
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      pass(Duration(seconds: away));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(lock.locked, locks, reason: '$away s');
    }
    auth.pass = false;
    await lock.unlock('r');
    expect(lock.locked, isTrue);
    auth.pass = true;
    await lock.unlock('r');
    expect(lock.locked, isFalse);
    await lock.clear();
    expect(lock.enabled, isFalse);
  });
}
