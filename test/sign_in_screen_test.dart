import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/router/app_router.dart';
import 'package:wizard_client/screens/login_screen.dart';
import 'package:wizard_client/screens/register_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/store_config_service.dart';

/// An app that starts on sign-in as checkout opens it, and shows the name of
/// whatever page it goes to next.
Widget app(ApiClient api) => Provider.value(
      value: api,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateInitialRoutes: (_) => [
          MaterialPageRoute(
              settings: const RouteSettings(name: Routes.landing),
              builder: (_) => const Scaffold(body: Text('home'))),
          MaterialPageRoute(
              settings: const RouteSettings(
                  name: Routes.login, arguments: Routes.checkout),
              builder: (_) => const LoginScreen())
        ],
        onGenerateRoute: (s) => MaterialPageRoute(
            settings: s,
            builder: (_) => s.name == Routes.register
                ? const RegisterScreen()
                : Scaffold(body: Text('page ${s.name}'))),
      ),
    );

final sent = <String, Map>{};

ApiClient server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      if (req.method == 'GET') {
        return http.Response('{"telegramSignIn": false}', 200);
      }
      sent[req.url.path] = jsonDecode(req.body) as Map;
      return http.Response(
        jsonEncode({
          'token': 't',
          'userId': 1,
          'username': 'sara',
          'storeId': 1,
          'permissions': []
        }),
        200);
    }));

Future<void> goBack(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    storeConfigService.applySessionStore(1);
  });

  testWidgets('username and password sign in and return to checkout',
      (tester) async {
    await tester.pumpWidget(app(server()));
    await tester.pumpAndSettle(); // the form follows the server's answer
    await tester.enterText(find.byType(TextField).first, 'sara');
    await tester.enterText(find.byType(TextField).last, 'secret-password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('page ${Routes.checkout}'), findsOneWidget);
    await goBack(tester);
    expect(find.text('home'), findsOneWidget);
    // Fuchsia has no device-details lookup (the plugin never answers in tests).
  }, variant: TargetPlatformVariant.only(TargetPlatform.fuchsia));

  testWidgets('a new customer registers and returns to checkout, not to the '
      'branch picker that empties the cart', (tester) async {
    await tester.pumpWidget(app(server()));
    await tester.pumpAndSettle(); // the form follows the server's answer
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'sara');
    await tester.enterText(find.byType(TextField).last, 'secret-password');
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('page ${Routes.checkout}'), findsOneWidget);
    // Without a mode the server would offer no pickup or delivery.
    expect((sent['/api/auth/register']!['sessionProperties'] as Map)['mode'],
        'NORMAL');
  }, variant: TargetPlatformVariant.only(TargetPlatform.fuchsia));
}
