import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../state/store_config_service.dart';
import '../models/address.dart';
import '../models/auth_session.dart';
import '../models/cart_item.dart';
import '../models/category.dart';
import '../models/order.dart';
import '../models/pay_result.dart';
import '../models/payment_method.dart';
import '../models/product.dart';
import '../models/product_page.dart';
import '../models/saved_card.dart';
import '../models/app_notice.dart';
import '../models/marketplace_company.dart';
import '../models/quote.dart';
import '../models/shop_brand.dart';
import '../models/store.dart';
import '../models/user_profile.dart';
import '../models/telegram_request.dart';
import 'api_exceptions.dart';
import 'app_info.dart';

class ApiClient {
  final http.Client _http;

  /// When set, this client talks to that server instead of the active one —
  /// used only to test and sign in to a candidate server before switching to
  /// it (see ConnectionSwitcher). The shared app client leaves it null.
  final String? _baseUrl;

  /// [authToken] supplies the signed-in customer's token. It is added to every
  /// call that does not set its own Authorization header, because Wizard
  /// requires a session on catalog, branch and settings calls once there is one.
  ///
  /// [onSessionExpired] runs when the server rejects that token. Wizard answers
  /// 401 to a stale token even on calls a signed-out visitor may make, so the
  /// app has to drop it to keep browsing.
  ApiClient(
      {http.Client? httpClient,
      String? baseUrl,
      String? Function()? authToken,
      Future<void> Function(String token)? onSessionExpired})
      : _http = _AuthClient(
            httpClient ?? http.Client(), authToken, onSessionExpired),
        _baseUrl = baseUrl;

  Map<String, String> _company() => {
        if (AppConfig.companyCode.isNotEmpty)
          'companyCode': AppConfig.companyCode,
      };

  Uri _uri(String path) =>
      Uri.parse('${_baseUrl ?? AppConfig.apiBaseUrl}$path');

  /// Reachability check for a candidate server: unauthenticated
  /// GET /api/config, 5s, no retry. Unlike [getConfig] it says *why* it
  /// failed. Returns null on success, otherwise a short human message.
  /// The raw exception text of the last failed [probe], for a "Details" view.
  String? lastProbeRaw;

  Future<String?> probe() async {
    lastProbeRaw = null;
    try {
      final resp = await _http
          .get(_uri('/api/config'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) {
        return 'Server answered HTTP ${resp.statusCode} — not a Wizard server, or wrong base path';
      }
      final body = jsonDecode(resp.body);
      if (body is! Map) {
        return 'Server answered, but not with Wizard config — wrong address?';
      }
      return null;
    } on FormatException catch (e) {
      lastProbeRaw = e.toString();
      return 'Server answered, but not with Wizard config — wrong address?';
    } catch (e) {
      final t = e.toString();
      lastProbeRaw = t;
      if (t.contains('TimeoutException')) {
        return 'No answer within 5 seconds — check host, port and network';
      }
      if (t.contains('HandshakeException') || t.contains('CERTIFICATE')) {
        return 'Secure connection failed — check HTTPS vs HTTP and the certificate';
      }
      if (t.contains('Connection refused')) {
        return 'Connection refused — nothing is listening on that host/port';
      }
      if (t.contains('Failed host lookup')) {
        return 'Host not found — check the name or IP';
      }
      return 'Cannot reach the server ($t)';
    }
  }

  Map<String, String> _headers({String? token}) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  /// Every non-2xx body is {"message": "..."}. Pulls that out, falling back
  /// to a generic string if the body doesn't parse.
  String _extractMessage(http.Response resp) {
    try {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return body['message'] as String? ??
          'Request failed (${resp.statusCode})';
    } catch (_) {
      return 'Request failed (${resp.statusCode})';
    }
  }

  /// Turns a failed login response into the specific exception: locked
  /// (429/423 or code ACCOUNT_LOCKED), wrong credentials with tries left, or
  /// the plain 401 an older backend sends. Reads snake_case and camelCase.
  ApiException _loginFailure(http.Response resp) {
    final msg = _extractMessage(resp);
    Map<String, dynamic> body = const {};
    try {
      body = jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (_) {}
    int? intOf(String a, String b) {
      final v = body[a] ?? body[b];
      return v is num ? v.toInt() : null;
    }

    final code = body['code'];
    if (code == 'ACCOUNT_LOCKED' ||
        code == 'TOO_MANY_REQUESTS' ||
        resp.statusCode == 429 ||
        resp.statusCode == 423) {
      return AccountLockedException(resp.statusCode, msg,
          code: code is String ? code : null,
          retryAfterSeconds: intOf('retry_after_seconds', 'retryAfterSeconds') ??
              int.tryParse(resp.headers['retry-after'] ?? ''));
    }
    if (resp.statusCode == 401) {
      return InvalidCredentialsException(401, msg,
          attemptsRemaining: intOf('attempts_remaining', 'attemptsRemaining'),
          maxAttempts: intOf('max_attempts', 'maxAttempts'));
    }
    return UnknownApiException(resp.statusCode, msg);
  }

  // Bounds every request the same way getConfig() already bounds itself.
  // Without this, a TCP connection that hangs rather than refuses (typical
  // of a real public IP behind a firewall/NAT, unlike a local address that
  // fails instantly) leaves `await request()` unresolved forever — no
  // exception ever fires, so callers' try/catch never triggers. On kiosk
  // startup that means main.dart's `await resolveStartupAuth(...)` (via
  // kioskLogin) never returns, runApp() is never called, and the native
  // splash stays up indefinitely — indistinguishable from a native crash,
  // but reproducible on any device/hardware pointed at an unreachable host.
  //
  // Retries once on any failure (timeout or otherwise) before giving up.
  // Real-world symptom this fixes: the first request in a fresh app
  // session pays for DNS + TCP + TLS setup, which can occasionally cross
  // the 8s bound on real kiosk/phone WiFi even though the backend itself
  // is healthy — the user was manually doing this exact retry by hand
  // (tapping "try again" and it working instantly the second time). One
  // bounded retry here does that automatically, in the one place every
  // endpoint already routes through, instead of patching each call site.
  // Does not retry a successful response with a non-2xx status — those
  // aren't exceptions here, each caller's own statusCode check handles
  // them; this only covers connection/timeout-class failures.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 8));
    } catch (_) {
      try {
        return await request().timeout(const Duration(seconds: 8));
      } catch (e) {
        throw NetworkException(e);
      }
    }
  }

  // ---- Auth --------------------------------------------------------

  // POST /api/auth/register
  Future<AuthSession> register(String username, String password,
      {Map<String, String>? sessionProperties}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/auth/register'),
        headers: _headers(),
        body: jsonEncode({
          ..._company(),
          'username': username,
          'password': password,
          if (sessionProperties != null) 'sessionProperties': sessionProperties,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return AuthSession.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 409) throw UsernameTakenException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/auth/login
  Future<AuthSession> login(String username, String password,
      {Map<String, String>? sessionProperties}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/auth/login'),
        headers: _headers(),
        body: jsonEncode({
          ..._company(),
          'username': username,
          'password': password,
          'appVersion': AppInfo.version,
          if (sessionProperties != null) 'sessionProperties': sessionProperties,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return AuthSession.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    throw _loginFailure(resp);
  }

  // ---- Telegram sign-in (docs/telegram-signin.md in the backend) ------

  /// Whether the server can sign customers in with Telegram; null when it
  /// could not be asked.
  Future<bool?> telegramSignInOffered() async {
    try {
      final resp = await _send(
          () => _http.get(_uri('/api/public/deployment'), headers: _headers()));
      if (resp.statusCode != 200) return null;
      return (jsonDecode(resp.body) as Map)['telegramSignIn'] == true;
    } catch (_) {
      return null;
    }
  }

  /// Sent once: a repeat would use up one of the visitor's limited starts.
  Future<TelegramRequest> telegramStart(
      {required String phone, required String language}) async {
    final resp = await _once(() => _http.post(
          _uri('/api/auth/telegram/start'),
          headers: _headers(),
          body: jsonEncode(
              {..._company(), 'phone': phone, 'language': language}),
        ));
    if (resp.statusCode != 200) throw _telegramFailure(resp);
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    return TelegramRequest(
        body['requestId'] as String, body['botLink'] as String?,
        codeSent: body['codeSent'] == true);
  }

  /// Sent once: the code works once, and a wrong one counts as an attempt.
  Future<AuthSession> telegramVerify(String requestId, String code,
      {Map<String, String>? sessionProperties}) async {
    final resp = await _once(() => _http.post(
          _uri('/api/auth/telegram/verify'),
          headers: _headers(),
          body: jsonEncode({
            'requestId': requestId,
            'code': code,
            'appVersion': AppInfo.version,
            if (sessionProperties != null)
              'sessionProperties': sessionProperties,
          }),
        ));
    if (resp.statusCode != 200) throw _telegramFailure(resp);
    return AuthSession.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<http.Response> _once(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 20));
    } catch (e) {
      throw NetworkException(e);
    }
  }

  TelegramSignInException _telegramFailure(http.Response resp) {
    var code = '';
    int? attemptsLeft;
    try {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      code = body['error']?.toString() ?? '';
      attemptsLeft = (body['attemptsLeft'] as num?)?.toInt();
    } catch (_) {}
    return TelegramSignInException(
        resp.statusCode, _extractMessage(resp), code, attemptsLeft);
  }

  // POST /api/auth/guest — Shopping mode only, creates throwaway account
  Future<AuthSession> guest({Map<String, String>? sessionProperties}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/auth/guest'),
        headers: _headers(),
        body: jsonEncode({
          ..._company(),
          if (sessionProperties != null)
            'sessionProperties': sessionProperties,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return AuthSession.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // POST /api/auth/logout
  Future<void> logout(String token) async {
    final resp = await _send(
      () =>
          _http.post(_uri('/api/auth/logout'), headers: _headers(token: token)),
    );
    if (resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // GET /api/auth/me/sessions — the signed-in user's own sessions
  Future<List<Map<String, dynamic>>> mySessions(String token) async {
    final resp = await _send(() =>
        _http.get(_uri('/api/auth/me/sessions'), headers: _headers(token: token)));
    if (resp.statusCode == 200) {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return (body['items'] as List).cast<Map<String, dynamic>>();
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // DELETE /api/auth/me/sessions/{ref}
  Future<void> endMySession(String token, String ref) async {
    final resp = await _send(() => _http.delete(
        _uri('/api/auth/me/sessions/${Uri.encodeComponent(ref)}'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/auth/me/sessions/sign-out-others
  Future<int> signOutOtherSessions(String token) async {
    final resp = await _send(() => _http.post(
        _uri('/api/auth/me/sessions/sign-out-others'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200) {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return (body['signedOut'] as num?)?.toInt() ?? 0;
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// GET /api/public/marketplace/companies — the companies that opted in to
  /// be listed. Empty when the call fails.
  Future<List<MarketplaceCompany>> marketplaceCompanies() async {
    final resp = await _send(
        () => _http.get(_uri('/api/public/marketplace/companies')));
    if (resp.statusCode != 200) return const [];
    final body = jsonDecode(utf8.decode(resp.bodyBytes));
    if (body is! List) return const [];
    return [
      for (final e in body)
        if (e is Map && (e['companyCode'] as String?)?.isNotEmpty == true)
          MarketplaceCompany.fromJson(
              Map<String, dynamic>.from(e), (p) => _uri(p).toString()),
    ];
  }

  /// GET /api/public/brand — the shop's name in each language and the full
  /// address of its logo (null when it has none). Null when the call fails
  /// or the deployment names no company: the app then says "Wizard".
  Future<ShopBrand?> publicBrand() async {
    final code = AppConfig.companyCode;
    if (code.isEmpty) return null;
    final resp = await _send(() => _http.get(_uri('/api/public/brand')
        .replace(queryParameters: {'companyCode': code})));
    if (resp.statusCode != 200) return null;
    final body = jsonDecode(resp.body);
    if (body is! Map) return null;
    String text(String key) => (body[key] as String?)?.trim() ?? '';
    final name = {
      if (text('nameEn').isNotEmpty) 'en': text('nameEn'),
      if (text('nameAr').isNotEmpty) 'ar': text('nameAr'),
    };
    final logo = text('logoUrl');
    return (
      takingOrders: body['takingOrders'] != false,
      themeKey: text('themeKey').isEmpty ? null : text('themeKey'),
      name: name,
      logoUrl: logo.isEmpty
          ? null
          : logo.startsWith('http')
              ? logo
              : _uri(logo).toString(),
    );
  }

  // ---- The shop's own pages and contacts (no sign-in needed) -----------

  Future<Map<String, dynamic>> _publicJson(
      String path, Map<String, String> query) async {
    final resp = await _send(() => _http.get(
        _uri(path).replace(queryParameters: {..._company(), ...query}),
        headers: _headers()));
    if (resp.statusCode != 200) {
      throw UnknownApiException(resp.statusCode, _extractMessage(resp));
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  /// The address of the company's page [key], or null when it has none.
  Future<Uri?> shopPageUrl(String key,
      {required String lang, int? storeId}) async {
    final body = await _publicJson('/api/public/pages', {
      'lang': lang,
      if (storeId != null) 'storeId': '$storeId',
    });
    for (final item in body['items'] as List<dynamic>? ?? const []) {
      if (item is Map && item['key'] == key && item['url'] is String) {
        final url = item['url'] as String;
        return url.startsWith('http') ? Uri.parse(url) : _uri(url);
      }
    }
    return null;
  }

  Future<({String? phone, String? whatsapp, String? email})>
      supportContact() async {
    final body = await _publicJson('/api/public/support', const {});
    String? text(String key) {
      final v = body[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return (
      phone: text('supportPhone'),
      whatsapp: text('supportWhatsapp'),
      email: text('supportEmail'),
    );
  }

  // ---- Own profile ----------------------------------------------------

  /// A picture or other resource's address (readable without signing in).
  String resourceUrl(int id) => _uri('/api/resources/$id').toString();

  Future<UserProfile> getProfile(String token) async => _profileFrom(await _send(
      () => _http.get(_uri('/api/profile'), headers: _headers(token: token))));

  /// Only the fields given change; an empty one is cleared.
  Future<UserProfile> updateProfile(
          String token, Map<String, String> changes) async =>
      _profileFrom(await _once(() => _http.put(_uri('/api/profile'),
          headers: _headers(token: token), body: jsonEncode(changes))));

  Future<UserProfile> uploadAvatar(String token, Uint8List png) async =>
      _profileFrom(await _once(() async {
        final request =
            http.MultipartRequest('PUT', _uri('/api/profile/avatar'))
              ..headers['Authorization'] = 'Bearer $token'
              ..files.add(http.MultipartFile.fromBytes('file', png,
                  filename: 'avatar.png'));
        return http.Response.fromStream(await _http.send(request));
      }));

  Future<UserProfile> deleteAvatar(String token) async =>
      _profileFrom(await _once(() => _http.delete(_uri('/api/profile/avatar'),
          headers: _headers(token: token))));

  UserProfile _profileFrom(http.Response resp) {
    if (resp.statusCode == 200) {
      return UserProfile.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    String? text(String key) {
      try {
        return (jsonDecode(resp.body) as Map<String, dynamic>)[key] as String?;
      } catch (_) {
        return null;
      }
    }

    throw ProfileException(resp.statusCode, msg,
        code: text('error'), field: text('field'));
  }

  /// GET /api/notifications — the customer's notices, newest first. Page
  /// with [beforeId].
  Future<({int unread, List<AppNotice> items})> notices(String token,
      {bool unreadOnly = false, int limit = 50, int? beforeId}) async {
    final resp = await _send(() => _http.get(
        _uri('/api/notifications').replace(queryParameters: {
          'unreadOnly': '$unreadOnly',
          'limit': '$limit',
          if (beforeId != null) 'beforeId': '$beforeId',
        }),
        headers: _headers(token: token)));
    if (resp.statusCode == 200) {
      final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      return (
        unread: (body['unreadCount'] as num?)?.toInt() ?? 0,
        items: [
          for (final e in body['items'] as List? ?? const [])
            AppNotice.fromJson(Map<String, dynamic>.from(e as Map))
        ],
      );
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  Future<void> markNoticeRead(String token, int id) =>
      _noticePost(token, '/api/notifications/$id/read');

  Future<void> markAllNoticesRead(String token) =>
      _noticePost(token, '/api/notifications/read-all');

  Future<void> _noticePost(String token, String path) async {
    final resp = await _once(
        () => _http.post(_uri(path), headers: _headers(token: token)));
    if (resp.statusCode == 204 || resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// GET or PUT /api/notifications/preferences. [changes] sends only the
  /// fields given; the answer is the full set. Staff accounts get 403.
  Future<Map<String, bool>> noticePreferences(String token,
      {Map<String, bool>? changes}) async {
    final uri = _uri('/api/notifications/preferences');
    final resp = changes == null
        ? await _send(() => _http.get(uri, headers: _headers(token: token)))
        : await _once(() => _http.put(uri,
            headers: _headers(token: token), body: jsonEncode(changes)));
    if (resp.statusCode == 200) {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return {
        for (final e in body.entries)
          if (e.value is bool) e.key: e.value as bool
      };
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// GET /api/profile/cards — the cards saved with the shop's card provider.
  /// Empty when there are none or the company takes no such provider.
  Future<List<SavedCard>> savedCards(String token) async {
    final resp = await _send(() => _http.get(_uri('/api/profile/cards'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200) {
      return [
        for (final e in jsonDecode(resp.body) as List)
          SavedCard.fromJson(Map<String, dynamic>.from(e as Map))
      ];
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  Future<void> deleteSavedCard(String token, String id) async {
    final resp = await _once(() => _http.delete(
        _uri('/api/profile/cards/${Uri.encodeComponent(id)}'),
        headers: _headers(token: token)));
    if (resp.statusCode == 204 || resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// GET /api/profile/export — everything the shop holds about the customer,
  /// as the JSON text the server built (no confirmation step).
  Future<String> exportMyData(String token) async {
    final resp = await _send(() => _http.get(_uri('/api/profile/export'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200) return utf8.decode(resp.bodyBytes);
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// DELETE /api/profile/account — erases the customer's personal data at
  /// once. [password] is needed only for an account that has one. A refusal
  /// is a [ProfileException] whose code is CONFIRM_REQUIRED, PASSWORD_REQUIRED,
  /// PASSWORD_WRONG, NOT_A_CUSTOMER, OPEN_ORDERS or CREDIT_BALANCE.
  Future<void> deleteAccount(String token, {String? password}) async {
    final resp = await _once(() => _http.delete(_uri('/api/profile/account'),
        headers: _headers(token: token),
        body: jsonEncode({
          'confirm': true,
          if (password != null && password.isNotEmpty) 'password': password,
        })));
    if (resp.statusCode == 204 || resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    String? code;
    try {
      code = (jsonDecode(resp.body) as Map<String, dynamic>)['error'] as String?;
    } catch (_) {}
    throw ProfileException(resp.statusCode, msg, code: code);
  }

  /// A 401 here means a wrong current password as often as an ended session,
  /// so it does not sign the customer out (see [_AuthClient]).
  Future<void> changePassword(String token,
      {required String current, required String next}) async {
    final resp = await _once(() => _http.patch(_uri(_passwordPath),
        headers: _headers(token: token),
        body: jsonEncode({'currentPassword': current, 'newPassword': next})));
    if (resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  static const _passwordPath = '/api/auth/me/password';

  // GET /api/auth/me — session check on app start
  Future<AuthSession> me(String token) async {
    final resp = await _send(
      () => _http.get(_uri('/api/auth/me'), headers: {
        ..._headers(token: token),
        'X-App-Version': AppInfo.version,
      }),
    );
    if (resp.statusCode == 200) {
      return AuthSession.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/auth/store
  Future<AuthSession> selectStore(String token, int storeId,
      {Map<String, String>? sessionProperties}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/auth/store'),
        headers: _headers(token: token),
        body: jsonEncode({
          'storeId': storeId,
          if (sessionProperties != null) 'sessionProperties': sessionProperties,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return AuthSession.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // GET /api/config — public, no auth. Returns system_properties as key→value map.
  Future<Map<String, String>> getConfig({int? orgId}) async {
    try {
      final uri = orgId == null
          ? _uri('/api/config')
          : _uri('/api/config').replace(queryParameters: {'orgId': '$orgId'});
      final resp = await _http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final raw = jsonDecode(resp.body) as Map<String, dynamic>;
        return raw.map((k, v) => MapEntry(k, v.toString()));
      }
    } catch (_) {}
    return {};
  }

  // GET /api/stores
  Future<List<Store>> getStores() async {
    final resp = await _send(() => _http.get(_uri('/api/stores')));
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list
          .map((e) => Store.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // GET /api/stores/admin — admin variant; returns full store tree including
  // non-public nodes. Requires MANAGE_STORES permission on the server.
  Future<List<Store>> getAdminStores(String token) async {
    final resp = await _send(
      () =>
          _http.get(_uri('/api/stores/admin'), headers: _headers(token: token)),
    );
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list
          .map((e) => Store.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 401) throw UnauthorizedException(401, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // ---- Products ------------------------------------------------------

  // GET /api/products/barcode/{barcode}?storeId={id}
  Future<Product> getProductByBarcode(String barcode, int storeId) async {
    final resp = await _send(
      () => _http.get(_uri(
        '/api/products/barcode/${Uri.encodeComponent(barcode)}',
      ).replace(queryParameters: {'storeId': '$storeId'})),
    );
    if (resp.statusCode == 200) {
      return Product.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw ProductNotFoundException(404, msg);
    if (resp.statusCode == 409) throw ProductNotSellableException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // GET /api/products?storeId=&page=&size=&categoryId=&sort=
  Future<ProductPage> getProducts({
    int? storeId,
    int page = 0,
    int size = 50,
    String? token,
    int? categoryId,
    String? sort,
  }) async {
    final resp = await _send(
      () => _http.get(
        _uri('/api/products').replace(queryParameters: {
          if (storeId != null) 'storeId': '$storeId',
          'page': '$page',
          'size': '$size',
          if (categoryId != null) 'categoryId': '$categoryId',
          if (sort != null) 'sort': sort,
        }),
        headers: _headers(token: token),
      ),
    );
    if (resp.statusCode == 200) {
      return ProductPage.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // GET /api/products/search?q=&storeId=&page=&size=
  Future<ProductPage> searchProducts({
    required String q,
    int? storeId,
    int page = 0,
    int size = 50,
    String? token,
  }) async {
    final resp = await _send(
      () => _http.get(
        _uri('/api/products/search').replace(queryParameters: {
          'q': q,
          if (storeId != null) 'storeId': '$storeId',
          'page': '$page',
          'size': '$size',
        }),
        headers: _headers(token: token),
      ),
    );
    if (resp.statusCode == 200) {
      return ProductPage.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // GET /api/categories?storeId=
  Future<List<Category>> getCategories({required int storeId}) async {
    final resp = await _send(
      () => _http.get(
        _uri('/api/categories')
            .replace(queryParameters: {'storeId': '$storeId'}),
      ),
    );
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list
          .map((e) => Category.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  /// How many sellable products the branch has, categorized or not.
  Future<int?> getAllProductCount({required int storeId}) async {
    final resp = await _send(() => _http.get(_uri('/api/categories/summary')
        .replace(queryParameters: {'storeId': '$storeId'})));
    if (resp.statusCode != 200) return null;
    return (jsonDecode(resp.body) as Map<String, dynamic>)['allProductCount']
        as int?;
  }

  // GET /api/products/{id}
  Future<Product> getProductDetail(int id) async {
    final resp = await _send(() => _http.get(_uri('/api/products/$id')));
    if (resp.statusCode == 200) {
      return Product.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw ProductNotFoundException(404, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // ---- Payment methods -----------------------------------------------

  // GET /api/payment-methods?storeId=&mode=
  Future<List<PaymentMethod>> getPaymentMethods(
      {required String mode, int? storeId}) async {
    final resp = await _send(
      () => _http.get(
        _uri('/api/payment-methods').replace(queryParameters: {
          'mode': mode,
          if (storeId != null) 'storeId': '$storeId',
        }),
      ),
    );
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list
          .map((e) => PaymentMethod.fromJson(e as Map<String, dynamic>))
          .where((m) => m.isSupported)
          .toList();
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // ---- Cart / order ----------------------------------------------------

  /// 403 on a new order: the company is suspended, or its plan has no
  /// online ordering.
  void _throwIfStoreClosed(http.Response resp, String msg) {
    if (resp.statusCode != 403) return;
    final code = _errorCode(resp);
    if (code == 'SUBSCRIPTION_SUSPENDED' ||
        (code == 'FEATURE_NOT_IN_PLAN' &&
            _field(resp, 'feature') == 'ONLINE_ORDERING')) {
      storeConfigService.setTakingOrders(false);
      throw StoreNotTakingOrdersException(403, msg);
    }
  }

  /// 403 SIGN_IN_FOR_COUPON: a signed-out visitor's quote may not carry a coupon.
  void _throwIfCouponNeedsSignIn(http.Response resp, String msg) {
    if (resp.statusCode == 403 && _errorCode(resp) == 'SIGN_IN_FOR_COUPON') {
      throw CouponRejectedException(403, msg, 'SIGN_IN_FOR_COUPON');
    }
  }

  String? _errorCode(http.Response resp) => _field(resp, 'error');

  String? _field(http.Response resp, String key) {
    try {
      final body = jsonDecode(resp.body);
      return body is Map ? body[key]?.toString() : null;
    } on FormatException {
      return null;
    }
  }

  /// 422 {error, message}: a refused coupon (COUPON_*) or a zero total.
  void _throwIfCouponRejected(http.Response resp, String msg) {
    if (resp.statusCode != 422) return;
    String code = '';
    String? reason;
    double? minimumAmount;
    try {
      final body = jsonDecode(resp.body);
      if (body is Map) {
        if (body['error'] != null) code = body['error'].toString();
        reason = body['reason']?.toString();
        minimumAmount = (body['minimumAmount'] as num?)?.toDouble();
      }
    } catch (_) {}
    if (code == 'SHIPPING_NOT_AVAILABLE') {
      throw ShippingNotAvailableException(422, msg,
          reason: reason, minimumAmount: minimumAmount);
    }
    throw CouponRejectedException(422, msg, code);
  }

  // POST /api/orders/quote
  Future<Quote> quote(List<CartItem> items,
      {int? storeId,
      String? token,
      String? couponCode,
      String? username,
      int? addressId}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/orders/quote'),
        headers: _headers(token: token),
        body: jsonEncode({
          if (storeId != null) 'storeId': storeId,
          if (couponCode != null) 'couponCode': couponCode,
          if (couponCode != null && username != null) 'username': username,
          if (addressId != null) 'addressId': addressId,
          'items': items.map((e) => e.toOrderLine()).toList(),
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return Quote.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    _throwIfCouponNeedsSignIn(resp, msg);
    _throwIfCouponRejected(resp, msg);
    if (resp.statusCode == 409) throw ProductNotSellableException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/orders
  Future<WizardOrder> createOrder(
    String orderId,
    List<CartItem> items, {
    int? storeId,
    String? username,
    String? token,
    String? couponCode,
    String? shippingMethod,
    int? addressId,
  }) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/orders'),
        headers: _headers(token: token),
        body: jsonEncode({
          if (storeId != null) 'storeId': storeId,
          'orderId': orderId,
          if (username != null) 'username': username,
          if (couponCode != null) 'couponCode': couponCode,
          if (shippingMethod != null) 'shippingMethod': shippingMethod,
          if (addressId != null) 'addressId': addressId,
          'items': items.map((e) => e.toOrderLine()).toList(),
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return WizardOrder.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    _throwIfStoreClosed(resp, msg);
    _throwIfCouponRejected(resp, msg);
    if (resp.statusCode == 409) throw ProductNotSellableException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // ---- Addresses (signed-in customers only) ---------------------------

  Future<List<Address>> getAddresses(String token) async {
    final resp = await _send(
        () => _http.get(_uri('/api/addresses'), headers: _headers(token: token)));
    if (resp.statusCode == 200) {
      return (jsonDecode(resp.body) as List<dynamic>)
          .map((e) => Address.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    if (resp.statusCode == 401) {
      throw UnauthorizedException(401, _extractMessage(resp));
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  Future<Address> saveAddress(String token, Address a) async {
    final resp = await _send(() => a.id == null
        ? _http.post(_uri('/api/addresses'),
            headers: _headers(token: token), body: jsonEncode(a.toJson()))
        : _http.put(_uri('/api/addresses/${a.id}'),
            headers: _headers(token: token), body: jsonEncode(a.toJson())));
    if (resp.statusCode == 200 || resp.statusCode == 201) {
      return Address.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    if (resp.statusCode == 401) {
      throw UnauthorizedException(401, _extractMessage(resp));
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  Future<void> setDefaultAddress(String token, int id) async {
    final resp = await _send(() => _http.put(
        _uri('/api/addresses/$id/default'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200 || resp.statusCode == 204) return;
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  Future<void> deleteAddress(String token, int id) async {
    final resp = await _send(() => _http.delete(_uri('/api/addresses/$id'),
        headers: _headers(token: token)));
    if (resp.statusCode == 200 || resp.statusCode == 204) return;
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // GET /api/orders?storeId=&page=&size= — paginated order history, newest first
  Future<List<WizardOrder>> getOrderHistory(String token,
      {int? storeId, int page = 0, int size = 10}) async {
    final resp = await _send(
      () => _http.get(
        _uri('/api/orders').replace(queryParameters: {
          if (storeId != null) 'storeId': '$storeId',
          'page': '$page',
          'size': '$size',
        }),
        headers: _headers(token: token),
      ),
    );
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list
          .map((e) => WizardOrder.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw UnknownApiException(resp.statusCode, _extractMessage(resp));
  }

  // DELETE /api/orders/{id} — user cancellation (CREATED only)
  Future<void> cancelOrder(String token, String orderId) async {
    final resp = await _send(
      () => _http.delete(_uri('/api/orders/$orderId'),
          headers: _headers(token: token)),
    );
    if (resp.statusCode == 200 || resp.statusCode == 204) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw OrderNotFoundException(404, msg);
    if (resp.statusCode == 409) throw OrderAlreadyPaidException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/orders/{id}/pay — Kiosk simulated
  Future<PayResult> pay(String orderId,
      {String? method, String? simulateOutcome}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/orders/$orderId/pay'),
        headers: _headers(),
        body: jsonEncode({
          if (method != null) 'method': method,
          if (simulateOutcome != null) 'simulateOutcome': simulateOutcome,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return PayResult.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw OrderNotFoundException(404, msg);
    if (resp.statusCode == 409) throw OrderAlreadyPaidException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // POST /api/orders/{id}/payment-session
  // providerMode: 'REDIRECT' (browser redirect).
  Future<PaymentSessionResult> createPaymentSession(String orderId,
      {required String provider,
      required String providerMode,
      bool saveCard = false}) async {
    final resp = await _send(
      () => _http.post(
        _uri('/api/orders/$orderId/payment-session'),
        headers: _headers(),
        body: jsonEncode({
          'provider': provider,
          'providerMode': providerMode,
          // The card page then lists the saved cards and offers to save this
          // one (the provider's own consent box).
          if (saveCard) 'saveCard': true,
        }),
      ),
    );
    if (resp.statusCode == 200) {
      return PaymentSessionResult.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw OrderNotFoundException(404, msg);
    if (resp.statusCode == 409) throw OrderAlreadyPaidException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  /// POST /api/orders/{id}/cash-on-delivery — the customer pays on delivery
  /// instead of online. Harmless to repeat. 400 COD_NOT_AVAILABLE when the
  /// shop has it switched off; 409 when the order is already paid or
  /// cancelled.
  Future<void> chooseCashOnDelivery(String orderId) async {
    final resp = await _send(() => _http.post(
        _uri('/api/orders/$orderId/cash-on-delivery'),
        headers: _headers()));
    if (resp.statusCode == 200) return;
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw OrderNotFoundException(404, msg);
    if (resp.statusCode == 409) throw OrderAlreadyPaidException(409, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // GET /api/orders/{id}
  Future<WizardOrder> getOrder(String orderId) async {
    final resp = await _send(() => _http.get(_uri('/api/orders/$orderId')));
    if (resp.statusCode == 200) {
      return WizardOrder.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    }
    final msg = _extractMessage(resp);
    if (resp.statusCode == 404) throw OrderNotFoundException(404, msg);
    throw UnknownApiException(resp.statusCode, msg);
  }

  // ── Odoo admin endpoints ──────────────────────────────────────────────────

  // ---- Resource Library -----------------------------------------------

  // ---- Admin user endpoints ------------------------------------------

  // ---- Admin edit endpoints -------------------------------------------

}

class PaymentSessionResult {
  final String redirectUrl;

  const PaymentSessionResult({required this.redirectUrl});

  factory PaymentSessionResult.fromJson(Map<String, dynamic> json) =>
      PaymentSessionResult(redirectUrl: json['redirectUrl'] as String);
}

class AdminPaymentMethodView {
  final int id;
  final String key;
  final Map<String, dynamic>? displayName;
  final String provider;
  final bool effectiveActive;
  final bool hasStoreOverride;

  const AdminPaymentMethodView({
    required this.id,
    required this.key,
    required this.displayName,
    required this.provider,
    required this.effectiveActive,
    required this.hasStoreOverride,
  });

  factory AdminPaymentMethodView.fromJson(Map<String, dynamic> json) =>
      AdminPaymentMethodView(
        id: (json['id'] as num).toInt(),
        key: json['key'] as String,
        displayName: json['displayName'] as Map<String, dynamic>?,
        provider: json['provider'] as String,
        effectiveActive: json['effectiveActive'] as bool? ?? true,
        hasStoreOverride: json['hasStoreOverride'] as bool? ?? false,
      );
}

class ResourceDirectory {
  final int id;
  final String name;
  const ResourceDirectory({required this.id, required this.name});
  factory ResourceDirectory.fromJson(Map<String, dynamic> json) =>
      ResourceDirectory(
          id: (json['id'] as num).toInt(), name: json['name'] as String);
}

class ResourceAsset {
  final int id;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final String sha256;
  const ResourceAsset({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256,
  });
  factory ResourceAsset.fromJson(Map<String, dynamic> json) => ResourceAsset(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        mimeType: json['mimeType'] as String,
        sizeBytes: (json['sizeBytes'] as num).toInt(),
        sha256: json['sha256'] as String,
      );
  bool get isImage => mimeType.startsWith('image/');
  bool get isHtml {
    if (mimeType == 'text/html') return true;
    final n = name.toLowerCase();
    return n.endsWith('.html') || n.endsWith('.htm');
  }

  String publicUrl(String store, String dir) => '/resource/$store/$dir/$name';
}

class ReceiptInfoData {
  final int storeId;
  final String? nameAr;
  final String? nameEn;
  final String? addressText;
  final String? vatNumber;
  final String? crNumber;
  final int? logoResourceId;
  final String? unpaidInvoiceTitle;
  final String? paidInvoiceTitle;

  const ReceiptInfoData({
    required this.storeId,
    this.nameAr,
    this.nameEn,
    this.addressText,
    this.vatNumber,
    this.crNumber,
    this.logoResourceId,
    this.unpaidInvoiceTitle,
    this.paidInvoiceTitle,
  });

  factory ReceiptInfoData.fromJson(Map<String, dynamic> json) =>
      ReceiptInfoData(
        storeId: (json['storeId'] as num).toInt(),
        nameAr: json['nameAr'] as String?,
        nameEn: json['nameEn'] as String?,
        addressText: json['addressText'] as String?,
        vatNumber: json['vatNumber'] as String?,
        crNumber: json['crNumber'] as String?,
        logoResourceId: json['logoResourceId'] == null
            ? null
            : (json['logoResourceId'] as num).toInt(),
        unpaidInvoiceTitle: json['unpaidInvoiceTitle'] as String?,
        paidInvoiceTitle: json['paidInvoiceTitle'] as String?,
      );
}

class LandingPageInfo {
  final String pageKey;
  final String scope; // "local" | "global"
  final String store;
  final String
      resourceUrl; // relative, e.g. /resource/root/pages/KIOSK_LANDING.html
  final String contentHash;

  const LandingPageInfo({
    required this.pageKey,
    required this.scope,
    required this.store,
    required this.resourceUrl,
    required this.contentHash,
  });

  factory LandingPageInfo.fromJson(Map<String, dynamic> json) =>
      LandingPageInfo(
        pageKey: json['page_key'] as String,
        scope: json['scope'] as String,
        store: json['store'] as String,
        resourceUrl: json['resource_url'] as String,
        contentHash: json['content_hash'] as String,
      );
}

/// Calls a signed-out visitor may make. Without a session the server cannot
/// tell which company is meant, so these name it with `?companyCode=`.
final _visitorPaths = RegExp(
    r'/api/(stores|categories(/summary)?|products(/search|/\d+|/barcode/[^/]+)?|orders/quote)$');

class _AuthClient extends http.BaseClient {
  final http.Client _inner;
  final String? Function()? _token;
  final Future<void> Function(String token)? _onSessionExpired;
  _AuthClient(this._inner, this._token, this._onSessionExpired);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final token = _token?.call();
    if (token != null) {
      request.headers.putIfAbsent('Authorization', () => 'Bearer $token');
    }
    var outgoing = request;
    final code = AppConfig.companyCode;
    if (code.isNotEmpty &&
        request is http.Request &&
        !request.headers.containsKey('Authorization') &&
        _visitorPaths.hasMatch(request.url.path)) {
      outgoing = http.Request(
          request.method,
          request.url.replace(queryParameters: {
            ...request.url.queryParameters,
            'companyCode': code,
          }))
        ..headers.addAll(request.headers)
        ..bodyBytes = request.bodyBytes;
    }
    final response = await _inner.send(outgoing);
    if (response.statusCode == 401 &&
        !request.url.path.endsWith(ApiClient._passwordPath) &&
        token != null &&
        request.headers['Authorization'] == 'Bearer $token') {
      await _onSessionExpired?.call(token);
    }
    return response;
  }

  @override
  void close() => _inner.close();
}
