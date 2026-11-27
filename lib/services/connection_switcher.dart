import 'dart:async';

import '../config/app_config.dart';
import '../config/connection_settings.dart';
import '../models/auth_session.dart';
import '../state/auth_service.dart';
import '../state/browsing_mode_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import 'api_client.dart';
import 'api_exceptions.dart';
import 'device_info_service.dart';

/// What the operator typed to sign in to the new server. Used once, never
/// stored: Normal = username + password,
/// Shopping = nothing (a guest account is created).
class SwitchCredentials {
  final String username;
  final String secret;
  const SwitchCredentials(this.username, this.secret);
}

class SwitchResult {
  final bool ok;

  /// Which step failed, for the message: 'address' | 'server' | 'login'.
  final String? failedStep;
  final String message;
  const SwitchResult.success(this.message)
      : ok = true,
        failedStep = null;
  const SwitchResult.failure(this.failedStep, this.message) : ok = false;
}

/// Moves the app to a different server without ever breaking the one that
/// works: the candidate is tested and signed in to with a separate client, and
/// only if both succeed is anything on the app changed. Any failure returns
/// early and leaves the current connection, session and cart untouched.
class ConnectionSwitcher {
  ConnectionSwitcher._();

  /// [customEnabled] = the switch position being applied. With it true,
  /// [custom] becomes the active server; with it false the app returns to
  /// the project default (and the saved custom fields are kept as they are).
  static Future<SwitchResult> apply({
    required bool customEnabled,
    required CustomConnection custom,
    required ApiClient activeApi,
    required OrderFlowController order,
    SwitchCredentials? credentials,
  }) async {
    // Where we are going.
    String targetUrl;
    if (customEnabled) {
      final err = custom.validate();
      if (err != null) return SwitchResult.failure('address', err);
      targetUrl = custom.url;
    } else {
      targetUrl = AppConfig.defaultApiBaseUrl;
    }

    // Same server as now — nothing to sign in to again, just record the choice.
    if (targetUrl == AppConfig.apiBaseUrl) {
      await _record(customEnabled, custom);
      return const SwitchResult.success('Already using this server');
    }

    final mode = browsingModeService.mode;
    // The username is optional: left blank, the one already signed in on this
    // device is reused, so the operator only types the PIN/password.
    final typedUser = credentials?.username.trim() ?? '';
    final username =
        typedUser.isNotEmpty ? typedUser : (authService.username ?? '');
    final secret = credentials?.secret ?? '';
    // No password typed (a guest account has none): switch the server anyway,
    // then try the token already on the device; if the new server refuses it,
    // the app is simply signed out.
    final keepToken = mode != BrowsingMode.shopping &&
        (username.isEmpty || secret.isEmpty);
    final signInAs = SwitchCredentials(username, secret);

    // 1) Is there a Wizard server there? Separate client, no token.
    final probeClient = ApiClient(baseUrl: targetUrl);
    final reachError = await probeClient.probe();
    if (reachError != null) return SwitchResult.failure('server', reachError);

    if (keepToken) {
      return _switchKeepingToken(
          customEnabled, custom, probeClient, activeApi, order, targetUrl);
    }

    // 2) Can we sign in? Same separate client; one attempt, no retry loop
    //    of our own (a wrong PIN counts toward the server's lockout).
    final AuthSession session;
    try {
      session = await _signIn(probeClient, mode, signInAs);
    } on AccountLockedException catch (e) {
      return SwitchResult.failure('login', loginFailureText(e));
    } on InvalidCredentialsException catch (e) {
      return SwitchResult.failure('login', loginFailureText(e));
    } on UnauthorizedException catch (e) {
      return SwitchResult.failure('login', 'Sign-in rejected: ${e.message}');
    } on ApiException catch (e) {
      return SwitchResult.failure('login', 'Sign-in failed: ${e.message}');
    } catch (e) {
      return SwitchResult.failure('login', 'Sign-in failed: $e');
    }
    if (session.token == null) {
      return const SwitchResult.failure(
          'login', 'Sign-in failed: the server returned no session');
    }

    // ── Both steps passed: now (and only now) change anything. ────────────
    // Best effort: end the old session on the old server while its address is
    // still active. Failure here doesn't matter.
    final oldToken = authService.token;
    if (oldToken != null) {
      try {
        await activeApi.logout(oldToken).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }

    await authService.resetForServerChange();
    await storeConfigService.resetForServerChange();
    order.reset();

    await _record(customEnabled, custom); // flips the active URL + notifies
    await authService.adoptSession(session);

    // Refresh what the new server owns. Both use the shared client, which now
    // resolves to the new address.
    final config = await activeApi.getConfig();
    authService.applyConfig(config);
    await authService.resolveDefaultStore(activeApi);

    return SwitchResult.success(customEnabled
        ? 'Connected to $targetUrl'
        : 'Back on the app default ($targetUrl)');
  }

  static Future<SwitchResult> _switchKeepingToken(
    bool customEnabled,
    CustomConnection custom,
    ApiClient probeClient,
    ApiClient activeApi,
    OrderFlowController order,
    String targetUrl,
  ) async {
    final kept = authService.token;
    AuthSession? session;
    if (kept != null) {
      try {
        session = await probeClient.me(kept).timeout(const Duration(seconds: 5));
      } catch (_) {
        session = null; // refused or unreachable: sign out below
      }
    }

    await storeConfigService.resetForServerChange();
    order.reset();
    await _record(customEnabled, custom);
    if (kept != null && session != null) {
      await authService.adoptKeptToken(kept, session);
    } else {
      await authService.resetForServerChange();
    }

    try {
      final config = await activeApi.getConfig();
      authService.applyConfig(config);
      if (authService.isLoggedIn) await authService.resolveDefaultStore(activeApi);
    } catch (_) {}

    final where = customEnabled ? targetUrl : 'the app default ($targetUrl)';
    return SwitchResult.success(kept != null && session != null
        ? 'Connected to $where, kept the current sign-in'
        : 'Connected to $where, signed out');
  }

  static Future<void> _record(bool enabled, CustomConnection custom) =>
      AppConfig.connection.save(enabled: enabled, custom: custom);

  static Future<AuthSession> _signIn(
      ApiClient api, BrowsingMode mode, SwitchCredentials? c) async {
    final device = await DeviceInfoService.load();
    switch (mode) {
      case BrowsingMode.normal:
        return api.login(c!.username.trim(), c.secret,
            sessionProperties: {'mode': mode.name.toUpperCase(), ...device});
      case BrowsingMode.shopping:
        return api.guest(sessionProperties: {'mode': mode.name.toUpperCase()});
    }
  }
}
