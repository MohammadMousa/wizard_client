import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

import 'connection_settings.dart';

class AppConfig {
  AppConfig._();

  /// The Custom Connection switch and its saved fields. Listen to this to
  /// react when the active server changes (footer, native log uploader).
  static final ConnectionSettings connection = ConnectionSettings();

  static const _buildDefine = String.fromEnvironment('API_BASE_URL');

  /// Web only: the host read from the deployed `config.json` (see
  /// [loadRuntimeConfig]). Empty on other platforms or when the file is
  /// missing or unusable.
  static String _runtimeApiBaseUrl = '';

  static const _buildCompanyCode = String.fromEnvironment('COMPANY_CODE');
  static String _runtimeCompanyCode = '';

  @visibleForTesting
  static set companyCodeForTest(String code) => _runtimeCompanyCode = code;

  static const _buildMarketplace = bool.fromEnvironment('MARKETPLACE');
  static bool _runtimeMarketplace = false;
  static bool _marketplaceMode = false;

  /// True for the marketplace build: `MARKETPLACE=true` (or `"marketplace":
  /// true` in the web config.json) and no company code of its own. The
  /// customer picks the company at runtime; the look stays Wizard's own.
  /// Fixed once at startup by [resolveMarketplace]; choosing a company later
  /// does not turn it off.
  static bool get isMarketplace => _marketplaceMode;

  /// Call once at startup, after [loadRuntimeConfig].
  static void resolveMarketplace() => _marketplaceMode =
      (_buildMarketplace || _runtimeMarketplace) && companyCode.isEmpty;

  /// The marketplace customer's pick; '' returns to the company list.
  static void setCompanyCode(String code) => _runtimeCompanyCode = code.trim();

  @visibleForTesting
  static set marketplaceForTest(bool value) => _marketplaceMode = value;

  /// The company this deployment sells for, sent with sign-in and registration.
  /// Empty on a single-company server. Web: `companyCode` in config.json;
  /// otherwise `--dart-define=COMPANY_CODE=...`.
  static String get companyCode => _runtimeCompanyCode.isNotEmpty
      ? _runtimeCompanyCode
      : _buildCompanyCode;

  /// Web only: reads `config.json` (`{"apiBaseUrl": "https://..."}`) served
  /// next to the app, so the host can be changed on the server without
  /// rebuilding or redeploying. The `?t=` stamp avoids a cached copy. Any
  /// failure just leaves the value empty and the next default applies.
  /// Call once at startup, before the first API call.
  static Future<void> loadRuntimeConfig() async {
    if (!kIsWeb) return;
    try {
      final res = await http.get(
        Uri.parse('config.json?t=${DateTime.now().millisecondsSinceEpoch}'),
      );
      if (res.statusCode != 200) return;
      final data = json.decode(utf8.decode(res.bodyBytes));
      final code = data is Map ? data['companyCode'] : null;
      if (code is String) _runtimeCompanyCode = code.trim();
      _runtimeMarketplace =
          data is Map && (data['marketplace'] == true || data['marketplace'] == 'true');
      final url = (data is Map ? data['apiBaseUrl'] : null) as String?;
      if (url != null && url.trim().startsWith('http')) {
        _runtimeApiBaseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
      }
    } catch (_) {
      _runtimeApiBaseUrl = '';
    }
  }

  /// Resolves in this order:
  /// 1. Custom Connection, when switched ON in Settings → Server Connection
  ///    (and its fields form a valid address). Overrides everything below.
  /// 2. Web only: the deployed `config.json` (see [loadRuntimeConfig]).
  /// 3. `--dart-define=API_BASE_URL=...` at build/run time — the project/build
  ///    default, and what Custom Connection OFF returns to.
  /// 4. Platform default — emulator alias on Android, origin host on web,
  ///    localhost elsewhere. On a real Android device this is unreachable, so
  ///    pass API_BASE_URL or turn Custom Connection on.
  ///
  /// Never hardcode a LAN IP here — use the Server Connection panel instead.
  static String get apiBaseUrl => resolveApiBaseUrl(
        customActive: connection.customActive,
        customUrl: connection.custom.url,
        runtimeConfig: _runtimeApiBaseUrl,
        buildDefine: _buildDefine,
        platformDefault: _platformDefault,
      );

  /// The default used when Custom Connection is OFF (deployed config, else
  /// build define, else platform default). Shown in Settings so the operator
  /// sees what OFF means.
  static String get defaultApiBaseUrl => _runtimeApiBaseUrl.isNotEmpty
      ? _runtimeApiBaseUrl
      : (_buildDefine.isNotEmpty ? _buildDefine : _platformDefault);

  static String get _platformDefault {
    if (kIsWeb) return 'http://${Uri.base.host}:8082';
    if (Platform.isAndroid) return 'http://10.0.2.2:8082';
    return 'http://localhost:8082';
  }

  /// Pure precedence rule — see [apiBaseUrl].
  static String resolveApiBaseUrl({
    required bool customActive,
    required String customUrl,
    required String buildDefine,
    required String platformDefault,
    String runtimeConfig = '',
  }) {
    if (customActive && customUrl.isNotEmpty) return customUrl;
    if (runtimeConfig.isNotEmpty) return runtimeConfig;
    if (buildDefine.isNotEmpty) return buildDefine;
    return platformDefault;
  }

  /// True while a Custom Connection is overriding the project default.
  static bool get isCustomConnectionActive => connection.customActive;

  /// [apiBaseUrl] with a "(custom)" marker when it isn't the project default —
  /// for the footer and Session info.
  static String get apiBaseUrlLabel =>
      isCustomConnectionActive ? '$apiBaseUrl (custom)' : apiBaseUrl;

  /// Runs the one-time move from the old single-URL setting. Call once after
  /// LocalPrefs.init().
  static Future<void> initConnection() => connection.migrateLegacy(
        hasBuildDefine: _buildDefine.isNotEmpty,
        isAndroid: !kIsWeb && Platform.isAndroid,
      );


}
