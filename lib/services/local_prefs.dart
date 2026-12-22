import 'package:shared_preferences/shared_preferences.dart';

import '../config/connection_settings.dart' show CustomConnection;

/// Thin persistence facade over SharedPreferences, so key names live in one
/// place. Must be initialized (awaited) before runApp, see main.dart.
class LocalPrefs {
  LocalPrefs._();

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static SharedPreferences get _p {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError(
          'LocalPrefs.init() must be awaited before use — see main.dart');
    }
    return prefs;
  }

  static const _kStoreId = 'wizard.store_id';

  static const _kDefaultStoreId = 'wizard.default_store_id';

  static const _kLocale = 'wizard.locale';

  static const _kAuthToken = 'wizard.auth_token';

  static int? get storeId => _p.getInt(_kStoreId);

  static Future<void> setStoreId(int value) => _p.setInt(_kStoreId, value);

  static Future<void> clearStoreIds() async {
    await _p.remove(_kStoreId);
    await _p.remove(_kDefaultStoreId);
  }

  static String? get locale => _p.getString(_kLocale);

  static Future<void> setLocale(String value) => _p.setString(_kLocale, value);

  /// The customer auth session token — persisted so a login survives an
  /// app restart. Cleared on logout, not just overwritten, since `remove`
  /// and `setString(null)` aren't the same thing in SharedPreferences.
  static String? get authToken => _p.getString(_kAuthToken);

  static Future<void> setAuthToken(String value) =>
      _p.setString(_kAuthToken, value);

  static Future<void> clearAuthToken() => _p.remove(_kAuthToken);

  // Diagnostic-only, temporary: gates TraceLog (see lib/services/trace_log.dart)
  // and MainActivity.logTrace's native-side writes — false by default, since
  // this shouldn't write to disk forever on every kiosk in the field. Two
  // ways to turn it on: this persisted Settings toggle (works on a device
  // already installed, no rebuild needed), or a `--dart-define=LOGGING=true`
  // build (see main.dart, which seeds this same persisted value from that
  // define on first run — from then on this toggle is the durable control).
  // Remove alongside the rest of the trace-logging system once no longer needed.
  static const _kLoggingEnabled = 'wizard.logging_enabled';

  static bool get loggingEnabled => _p.getBool(_kLoggingEnabled) ?? false;

  static Future<void> setLoggingEnabled(bool value) =>
      _p.setBool(_kLoggingEnabled, value);

  // The dashboard's switch: organization property `enable_logging` ("true"
  // turns it on). Only the last value the server actually returned is kept,
  // so an unreachable server never flips it. Logging is on when EITHER this
  // OR the local Settings switch above is on; with both off there are no
  // logs at all (no trace file, no SDK lines, no uploads).
  static const _kRemoteLoggingEnabled = 'wizard.remote_logging_enabled';

  static bool get remoteLoggingEnabled =>
      _p.getBool(_kRemoteLoggingEnabled) ?? false;

  static Future<void> setRemoteLoggingEnabled(bool value) =>
      _p.setBool(_kRemoteLoggingEnabled, value);

  static bool get effectiveLoggingEnabled =>
      loggingEnabled || remoteLoggingEnabled;

  // Custom Connection — an explicit override of the project/build default
  // server. The fields are kept while the switch is OFF and change only when
  // the user edits them. Persisted so kiosk devices survive reboots.
  static const _kCustomConnEnabled = 'wizard.custom_conn_enabled';

  static const _kCustomConnScheme = 'wizard.custom_conn_scheme';

  static const _kCustomConnHost = 'wizard.custom_conn_host';

  static const _kCustomConnPort = 'wizard.custom_conn_port';

  static const _kCustomConnBasePath = 'wizard.custom_conn_base_path';

  static bool get customConnectionEnabled =>
      _p.getBool(_kCustomConnEnabled) ?? false;

  static Future<void> setCustomConnectionEnabled(bool value) =>
      _p.setBool(_kCustomConnEnabled, value);

  static String get customConnScheme =>
      _p.getString(_kCustomConnScheme) ?? 'http';

  static String get customConnHost => _p.getString(_kCustomConnHost) ?? '';

  static int? get customConnPort => _p.getInt(_kCustomConnPort);

  static String get customConnBasePath =>
      _p.getString(_kCustomConnBasePath) ?? '';

  static Future<void> setCustomConnection(CustomConnection c) async {
    await _p.setString(_kCustomConnScheme, c.scheme);
    await _p.setString(_kCustomConnHost, c.host);
    if (c.port == null) {
      await _p.remove(_kCustomConnPort);
    } else {
      await _p.setInt(_kCustomConnPort, c.port!);
    }
    await _p.setString(_kCustomConnBasePath, c.basePath);
  }

  // Old single-URL setting, read only by the one-time migration.
  static const _kLegacyApiBaseUrl = 'wizard.api_base_url';

  static String? get legacyApiBaseUrl => _p.getString(_kLegacyApiBaseUrl);

  static Future<void> clearLegacyApiBaseUrl() => _p.remove(_kLegacyApiBaseUrl);

  static const _kThemeMode = 'wizard.theme_mode';
  static String? get themeMode => _p.getString(_kThemeMode);
  static Future<void> setThemeMode(String value) =>
      _p.setString(_kThemeMode, value);

  /// The way of receiving an order the checkout starts on.
  static const _kShippingMethod = 'wizard.default_shipping';
  static String? get defaultShippingMethod => _p.getString(_kShippingMethod);
  static Future<void> setDefaultShippingMethod(String value) =>
      _p.setString(_kShippingMethod, value);

  static const _kBiometricLock = 'wizard.biometric_lock';
  static bool get biometricLock => _p.getBool(_kBiometricLock) ?? false;
  static Future<void> setBiometricLock(bool value) =>
      _p.setBool(_kBiometricLock, value);

  static const _kCompanyTheme = 'wizard.company_theme';
  static String? get companyThemeKey => _p.getString(_kCompanyTheme);
  static Future<void> setCompanyThemeKey(String? value) => value == null
      ? _p.remove(_kCompanyTheme)
      : _p.setString(_kCompanyTheme, value);

  static const _kDarkTheme = 'wizard.dark_theme';
  static bool get darkTheme => _p.getBool(_kDarkTheme) ?? false;
  static Future<void> setDarkTheme(bool value) =>
      _p.setBool(_kDarkTheme, value);

  /// Marketplace build: the company the customer last picked.
  static const _kMarketplaceCompany = 'wizard.marketplace_company';
  static String? get marketplaceCompany => _p.getString(_kMarketplaceCompany);
  static Future<void> setMarketplaceCompany(String? value) => value == null
      ? _p.remove(_kMarketplaceCompany)
      : _p.setString(_kMarketplaceCompany, value);
}
