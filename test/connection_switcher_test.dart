import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/config/app_config.dart';
import 'package:wizard_client/config/connection_settings.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/connection_switcher.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';

/// Minimal stand-in for a Wizard backend: /api/config, login, stores.
Future<HttpServer> fakeServer({required String pin}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final body = await utf8.decoder.bind(req).join();
    req.response.headers.contentType = ContentType.json;
    switch ('${req.method} ${req.uri.path}') {
      case 'GET /api/config':
        req.response.write('{"appName":"{\\"en\\":\\"Fake\\"}"}');
      case 'POST /api/auth/login':
        if ((jsonDecode(body) as Map)['password'] == pin) {
          req.response.write(
              '{"token":"NEW-TOKEN","userId":7,"username":"dev","storeId":3,"mode":"NORMAL","permissions":[]}');
        } else {
          req.response.statusCode = 401;
          req.response.write('{"message":"Invalid credentials"}');
        }
      case 'GET /api/stores':
        req.response.write('[]');
      default:
        req.response.statusCode = 404;
        req.response.write('{"message":"nope"}');
    }
    await req.response.close();
  });
  return server;
}

void main() {
  late OrderFlowController order;
  late ApiClient api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    await AppConfig.connection
        .save(enabled: false, custom: CustomConnection.empty);
    authService.token = 'OLD-TOKEN';
    api = ApiClient();
    order = OrderFlowController(api);
  });

  test('unreachable server: nothing changes', () async {
    final before = AppConfig.apiBaseUrl;
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: const CustomConnection(host: '127.0.0.1', port: 1),
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '123456'),
    );
    expect(r.ok, isFalse);
    expect(r.failedStep, 'server');
    expect(AppConfig.apiBaseUrl, before);
    expect(authService.token, 'OLD-TOKEN');
    expect(AppConfig.connection.customEnabled, isFalse);
  });

  test('wrong password: server reached but nothing changes', () async {
    final server = await fakeServer(pin: '123456');
    addTearDown(() => server.close(force: true));
    final before = AppConfig.apiBaseUrl;
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: CustomConnection(host: '127.0.0.1', port: server.port),
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '999999'),
    );
    expect(r.ok, isFalse);
    expect(r.failedStep, 'login');
    expect(AppConfig.apiBaseUrl, before);
    expect(authService.token, 'OLD-TOKEN');
  });

  test('success: switches, new token, no credentials stored, fields kept',
      () async {
    final server = await fakeServer(pin: '123456');
    addTearDown(() => server.close(force: true));
    final custom = CustomConnection(host: '127.0.0.1', port: server.port);
    final r = await ConnectionSwitcher.apply(
      customEnabled: true,
      custom: custom,
      activeApi: api,
      order: order,
      credentials: const SwitchCredentials('dev', '123456'),
    );
    expect(r.ok, isTrue, reason: r.message);
    expect(AppConfig.apiBaseUrl, custom.url);
    expect(AppConfig.apiBaseUrlLabel, endsWith('(custom)'));
    expect(authService.token, 'NEW-TOKEN');
    expect(LocalPrefs.authToken, 'NEW-TOKEN');
    // Only the token is kept, never what was typed.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().map(prefs.get), isNot(contains('123456')));

    // Turning OFF returns to the default and keeps the saved custom fields.
    final saved = AppConfig.connection.custom;
    expect(saved, custom);
    await AppConfig.connection.setEnabled(false);
    expect(AppConfig.connection.custom, custom);
  });
}
