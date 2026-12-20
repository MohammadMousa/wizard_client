import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/auth_session.dart';
import '../models/store.dart';
import '../models/user_profile.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import 'app_lock.dart';
import '../services/device_info_service.dart';
import '../services/local_prefs.dart';
import 'browsing_mode_service.dart';
import 'locale_service.dart';
import 'permission_service.dart';
import 'store_config_service.dart';

/// Customer identity: an opaque Bearer token looked up server-side. Anonymous
/// until the customer signs in, which is required to place an order.
class AuthService extends ChangeNotifier {
  String? token;
  int? userId;
  String? username;
  int? sessionStoreId;
  int? organizationId;
  int? defaultStoreId;
  String? mode;

  bool get isLoggedIn => token != null;

  /// The customer's name and phone from their profile, for the header avatar
  /// and the profile sheet. Loaded by [loadFirstName]; null until then or
  /// when empty.
  String? firstName;
  String? lastName;
  String? profilePhone;
  int? avatarResourceId;
  String? _firstNameToken;

  /// Takes a freshly read or saved profile, so the header and the account
  /// screens change together.
  void applyProfile(UserProfile profile) {
    _firstNameToken = token;
    firstName = profile.firstName;
    lastName = profile.lastName;
    profilePhone = profile.phone;
    avatarResourceId = profile.avatarResourceId;
    notifyListeners();
  }

  /// What the profile sheet calls the customer: the full name, else the
  /// phone number, else null (the caller falls back to the username).
  String? get profileTitle {
    final full = [firstName, lastName]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .join(' ');
    if (full.isNotEmpty) return full;
    final phone = profilePhone;
    // Left to right, so "+966…" keeps its plus sign in front in Arabic.
    return phone == null ? null : '\u2066$phone\u2069';
  }

  /// The avatar's letter: the first name's first letter, or null for the
  /// person icon. Never the username: for a phone account that is a number.
  String? get avatarLetter {
    final name = firstName;
    if (token == null || name == null || name.isEmpty) return null;
    return name.characters.first.toUpperCase();
  }

  /// Reads the first name once per session; safe to call on every build.
  Future<void> loadFirstName(ApiClient api) async {
    final t = token;
    if (t == null || _firstNameToken == t) return;
    _firstNameToken = t;
    final UserProfile profile;
    try {
      profile = await api.getProfile(t);
    } on NetworkException {
      _firstNameToken = null; // try again on a later build
      return;
    } catch (_) {
      return; // refused: the header keeps its icon
    }
    if (token != t) return;
    applyProfile(profile);
  }
  bool get hasSelectedStore => sessionStoreId != null;

  void applyConfig(Map<String, String> config) {
    if (config.isNotEmpty) {
      storeConfigService
          .setPricesExcludeVat(config['prices_exclude_vat'] == 'true');
    }
    final appNameJson = config['appName'];
    if (appNameJson != null && appNameJson.isNotEmpty) {
      try {
        final nameMap = jsonDecode(appNameJson) as Map<String, dynamic>;
        storeConfigService.setAppName(nameMap);
      } catch (_) {}
    }
  }

  void _applySession(AuthSession session, {String? tokenOverride}) {
    if (tokenOverride != null && tokenOverride != token) {
      firstName = null; // another account: its name is loaded again
      lastName = null;
      profilePhone = null;
      avatarResourceId = null;
      _firstNameToken = null;
    }
    if (tokenOverride != null) token = tokenOverride;
    userId = session.userId;
    username = session.username;
    sessionStoreId = session.storeId;
    if (session.organizationId != null) {
      organizationId = session.organizationId;
    }
    defaultStoreId = session.defaultStoreId;
    mode = session.mode;

    // Read defaultStoreId from properties map (takes precedence over top-level field,
    // since the backend is moving toward the properties map as the canonical source).
    final propsDefaultStore = session.properties?['defaultStoreId'];
    final defaultFromProps =
        propsDefaultStore != null ? int.tryParse(propsDefaultStore) : null;
    // Falls back to the session's own bound storeId last — the Kiosk device
    // login response has no defaultStoreId at all (a device is pinned to
    // one store, not "defaulted" to one), so without this fallback a fresh
    // device login would leave storeConfigService (and therefore the
    // displayed currency/name) resolving to whichever store happens to
    // come first from GET /api/stores, not the device's own store.
    final effectiveDefault =
        defaultFromProps ?? session.defaultStoreId ?? session.storeId;
    if (storeConfigService.storeId == null && effectiveDefault != null) {
      storeConfigService.setStoreId(effectiveDefault, persist: false);
    }

    // Read app name from properties and store it for the UI.
    final appNameJson = session.properties?['appName'];
    if (appNameJson != null) {
      try {
        final nameMap = jsonDecode(appNameJson) as Map<String, dynamic>;
        storeConfigService.setAppName(nameMap);
      } catch (_) {}
    }

    // Cache resolved permissions for this user+store context.
    permissionService.update(session.permissions);
  }

  // Wizard Rules (Auth): no password stored locally, for any login type —
  // only the token, validated via GET /api/auth/me on the next start (see
  // resolveStartupAuth). A rejected/expired token means signing in again
  // by hand, never a silent replay of a cached password.
  Future<void> register(ApiClient api, String username, String password) async {
    final browsingStoreId = storeConfigService.storeId;
    // The server offers pickup and delivery only to a session that says its
    // mode, and registering starts a session just as signing in does.
    final currentMode = browsingModeService.mode.name.toUpperCase();
    final device = await DeviceInfoService.load();
    final session = await api.register(username, password,
        sessionProperties: {'mode': currentMode, ...device});
    _applySession(session, tokenOverride: session.token);
    await LocalPrefs.setAuthToken(session.token!);
    await _keepBrowsingStore(api, browsingStoreId);
    notifyListeners();
  }

  Future<void> login(ApiClient api, String username, String password) async {
    final browsingStoreId = storeConfigService.storeId;
    final currentMode = browsingModeService.mode.name.toUpperCase();
    final device = await DeviceInfoService.load();
    final session = await api.login(username, password,
        sessionProperties: {'mode': currentMode, ...device});
    _applySession(session, tokenOverride: session.token);
    await LocalPrefs.setAuthToken(session.token!);
    await _keepBrowsingStore(api, browsingStoreId);
    notifyListeners();
  }

  /// Signs in with the code the shop's Telegram bot sent.
  Future<void> loginWithTelegram(
      ApiClient api, String requestId, String code) async {
    final browsingStoreId = storeConfigService.storeId;
    final currentMode = browsingModeService.mode.name.toUpperCase();
    final device = await DeviceInfoService.load();
    final session = await api.telegramVerify(requestId, code,
        sessionProperties: {'mode': currentMode, ...device});
    _applySession(session, tokenOverride: session.token);
    await LocalPrefs.setAuthToken(session.token!);
    await _keepBrowsingStore(api, browsingStoreId);
    notifyListeners();
  }

  /// A new session starts on the company's default branch. The customer's cart
  /// was priced at the branch they were browsing, so the session moves there;
  /// otherwise the order would silently go to the default branch. If that
  /// branch is refused, the app shows the session's branch instead.
  Future<void> _keepBrowsingStore(ApiClient api, int? browsingStoreId) async {
    if (browsingStoreId == null || browsingStoreId == sessionStoreId) return;
    try {
      await selectStore(api, browsingStoreId);
    } on ApiException {
      final fallback = sessionStoreId;
      if (fallback != null) {
        storeConfigService.setStoreId(fallback, persist: false);
      }
    }
  }

  /// The server rejected [rejected]: sign out locally so browsing carries on.
  Future<void> expireSession(String rejected) async {
    if (token != rejected) return;
    _clearSessionMemory();
    await LocalPrefs.clearAuthToken();
    notifyListeners();
  }

  /// Creates a throwaway Shopping guest session. No credentials cached —
  /// guest accounts are ephemeral and recreated fresh each time.
  Future<void> loginAsGuest(ApiClient api) async {
    final session = await api.guest(sessionProperties: {
      'mode': browsingModeService.mode.name.toUpperCase(),
    });
    _applySession(session, tokenOverride: session.token);
    await LocalPrefs.setAuthToken(session.token!);
    // No credentials to cache — guest has no password we know.
    notifyListeners();
  }

  /// Explicit user-initiated logout.
  Future<void> logout(ApiClient api) async {
    final t = token;
    _clearSessionMemory();
    await LocalPrefs.clearAuthToken();
    notifyListeners();
    if (t != null) {
      try {
        await api.logout(t);
      } catch (_) {
        // Already logged out locally — server-side failure doesn't undo that.
      }
    }
  }

  void _clearSessionMemory() {
    token = null;
    firstName = null;
    lastName = null;
    profilePhone = null;
    avatarResourceId = null;
    _firstNameToken = null;
    userId = null;
    username = null;
    sessionStoreId = null;
    defaultStoreId = null;
    mode = null;
    permissionService.clear();
    if (appLock.enabled) appLock.clear();
  }

  /// Drops the session and every locally cached credential because they
  /// belong to a server the app is leaving. No server call — the caller
  /// does any best-effort logout on the old server first.
  Future<void> resetForServerChange() async {
    _clearSessionMemory();
    await LocalPrefs.clearAuthToken();
    notifyListeners();
  }

  /// Takes over a session that was just created on the new server by a
  /// separate client. Persists the token only — never the username/PIN or
  /// password the operator typed.
  Future<void> adoptSession(AuthSession session) async {
    _applySession(session, tokenOverride: session.token);
    await LocalPrefs.setAuthToken(session.token!);
    notifyListeners();
  }

  /// Keeps the token that was already on the device after a server change,
  /// because the new server accepted it. Nothing typed, nothing stored but
  /// the token itself.
  Future<void> adoptKeptToken(String keptToken, AuthSession session) async {
    token = keptToken;
    _applySession(session);
    await LocalPrefs.setAuthToken(keptToken);
    notifyListeners();
  }

  Future<void> selectStore(ApiClient api, int storeId) async {
    final t = token;
    if (t == null) throw StateError('selectStore() called while logged out');
    final currentMode = browsingModeService.mode.name.toUpperCase();
    final device = await DeviceInfoService.load();
    final session = await api.selectStore(t, storeId,
        sessionProperties: {'mode': currentMode, ...device});
    _applySession(session);
    notifyListeners();
  }

  /// Startup: keep the saved token if the server accepts it; otherwise stay
  /// signed out (normal mode browses anonymously). Shopping mode, not
  /// reachable yet, creates a guest session instead.
  Future<void> resolveStartupAuth(ApiClient api, BrowsingMode mode) async {
    // Load public system config (appName, etc.) before any auth so the title
    // shows immediately even in kiosk mode with no cached login.
    applyConfig(await api.getConfig());

    final cachedToken = LocalPrefs.authToken;

    if (cachedToken != null) {
      try {
        final session =
            await api.me(cachedToken).timeout(const Duration(seconds: 5));
        token = cachedToken;
        _applySession(session);
        notifyListeners();
        // Fall through to resolveDefaultStore below — _applySession sets
        // storeId from the session but never sets storeCurrency (it's not in
        // the auth response). Without resolveDefaultStore, currency stays null
        // after every restart for logged-in users and the cart shows no symbol.
      } on UnauthorizedException {
        // Really rejected (revoked/invalidated), not just unreachable —
        // drop it. Never re-authenticated from a cached password (Wizard
        // Rules, Auth — no credentials stored locally, any login type):
        // Shopping falls through to a fresh guest account below, Normal
        // stays logged out until the person signs in again by hand.
        await LocalPrefs.clearAuthToken();
      } catch (_) {
        // Network/timeout — keep token but still resolve currency if possible.
        token = cachedToken;
        notifyListeners();
      }
    }

    if (token == null && mode == BrowsingMode.shopping) {
      try {
        await loginAsGuest(api);
      } catch (_) {
        // Backend unreachable — stay logged out, surface error at checkout.
      }
    }

    // Always ensure store currency is resolved — it's in-memory only and
    // lost on every restart regardless of auth state.
    await resolveDefaultStore(api);
    await _applyStartupLanguageSeed(api);
  }

  /// Applies the org's default_language right at startup, as soon as
  /// organizationId is known (from the login just above) — NOT on the
  /// Landing screen's later periodic timer, which is deliberately delayed to
  /// avoid piling onto this same startup network burst. That delay makes
  /// sense for the (heavier) landing-page-refresh check; it does not make
  /// sense for one small language field, so this reads it separately, here,
  /// right after login.
  Future<void> _applyStartupLanguageSeed(ApiClient api) async {
    final orgId = organizationId;
    if (orgId == null) return;
    try {
      final config = await api.getConfig(orgId: orgId);
      applyLanguageSeed(config);
      if (config.isNotEmpty) {
        storeConfigService
            .setPricesExcludeVat(config['prices_exclude_vat'] == 'true');
      }
    } catch (_) {
      // Network hiccup — the periodic check on Landing will pick it up later.
    }
  }

  /// Fetches the server's store list and resolves currency + display name in-memory.
  /// Honors the preferred store (from LocalPrefs). If it's a non-public store
  /// (parent/admin node), falls back to the admin store list when logged in.
  /// Never writes to LocalPrefs.
  Future<void> resolveDefaultStore(ApiClient api) async {
    if (storeConfigService.storeCurrency != null) return;
    try {
      final preferredId = storeConfigService.storeId;
      List<Store> stores = await api.getStores();

      Store? preferred = preferredId != null
          ? stores.where((s) => s.id == preferredId).firstOrNull
          : null;

      // Preferred store not in public list (e.g. admin/parent node) — try admin list.
      if (preferred == null && preferredId != null && token != null) {
        try {
          final adminStores = await api.getAdminStores(token!);
          preferred = adminStores.where((s) => s.id == preferredId).firstOrNull;
          if (stores.isEmpty) stores = adminStores;
        } catch (_) {}
      }

      final Store? s = preferred ?? (stores.isNotEmpty ? stores.first : null);
      if (s != null) {
        storeConfigService.applySessionStore(s.id,
            displayName: s.displayName?.cast<String, dynamic>(),
            slug: s.name,
            currency: s.currency);
      }
    } catch (_) {
      // Non-fatal — user hits StorePicker if they try to browse with no store.
    }
  }
}

final authService = AuthService();
