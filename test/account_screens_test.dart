import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/auth_session.dart';
import 'package:wizard_client/router/app_router.dart';
import 'package:wizard_client/screens/profile_screen.dart';
import 'package:wizard_client/screens/settings_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/api_exceptions.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/browsing_mode_service.dart';
import 'package:wizard_client/state/locale_service.dart';
import 'package:wizard_client/state/permission_service.dart';
import 'package:wizard_client/state/store_config_service.dart';
import 'package:wizard_client/state/theme_service.dart';

Map<String, Object?> profile = {};
final sent = <String>[];
var expired = 0;

ApiClient server({int passwordStatus = 200}) => ApiClient(
    baseUrl: 'http://x',
    authToken: () => authService.token,
    onSessionExpired: (_) async => expired++,
    httpClient: MockClient((req) async {
      if (req.method != 'GET') sent.add('${req.method} ${req.body}');
      if (req.url.path.endsWith('/me/password')) {
        return http.Response('{"message":"no"}', passwordStatus);
      }
      return http.Response(jsonEncode(profile), 200);
    }));

Future<void> signIn(String username) => authService.adoptSession(AuthSession(
    token: 't-$username',
    userId: 1,
    username: username,
    storeId: 1,
    permissions: const {}));

Widget app(ApiClient api, Widget page, {Object? arguments}) => MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: authService),
        ChangeNotifierProvider.value(value: localeService),
        ChangeNotifierProvider.value(value: themeService),
        ChangeNotifierProvider.value(value: permissionService),
        ChangeNotifierProvider.value(value: browsingModeService),
        ChangeNotifierProvider.value(value: storeConfigService),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateRoute: (s) => MaterialPageRoute(
            settings: RouteSettings(name: s.name, arguments: arguments),
            builder: (_) => page),
      ),
    );

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    await authService.resetForServerChange();
    profile = {'username': 'sara', 'firstName': 'Sara', 'phone': '+966500000000'};
    sent.clear();
    expired = 0;
  });

  test('a wrong current password does not sign the customer out', () async {
    await signIn('sara');
    final api = server(passwordStatus: 401);
    await expectLater(
        api.changePassword(authService.token!, current: 'a', next: 'b'),
        throwsA(isA<UnauthorizedException>()));
    expect(expired, 0);
  });

  testWidgets('only the changed profile fields are sent', (tester) async {
    tall(tester);
    await signIn('sara');
    await tester.pumpWidget(app(server(), const ProfileScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Change password'), findsWidgets);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Sara'), 'Sarah');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(sent.single, 'PUT {"firstName":"Sarah"}');
    expect(authService.firstName, 'Sara'); // what the server answered
  });

  testWidgets('a refused save is explained from the server code',
      (tester) async {
    tall(tester);
    await signIn('sara');
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((req) async => req.method == 'GET'
            ? http.Response(jsonEncode(profile), 200)
            : http.Response('{"error":"EMAIL_TAKEN","field":"email"}', 409)));
    await tester.pumpWidget(app(api, const ProfileScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'a@b.co');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This email is used by another account'), findsOneWidget);
  });

  testWidgets('a Telegram account has no password and a fixed number',
      (tester) async {
    tall(tester);
    await signIn('tg-1');
    profile = {
      'username': 'tg-1',
      'phone': '+966500000000',
      'phoneVerified': true
    };
    await tester.pumpWidget(app(server(), const ProfileScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Change password'), findsNothing);
    final phone = tester.widget<TextField>(
        find.widgetWithText(TextField, '+966500000000'));
    expect(phone.readOnly, isTrue);
  });

  testWidgets('customers get settings without the developer part',
      (tester) async {
    tall(tester);
    await tester.pumpWidget(app(server(), const SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Session info'), findsNothing);
    await tester.tap(find.text('Order updates'));
    await tester.pump();
    expect(find.text('Not available yet'), findsOneWidget);
    await tester.tap(find.text('Delivery'));
    await tester.pumpAndSettle();
    expect(LocalPrefs.defaultShippingMethod, 'FREE_SHIPPING');
  });

  testWidgets('a scanned settings code still opens the developer part',
      (tester) async {
    tall(tester);
    await tester.pumpWidget(app(server(), const SettingsScreen(),
        arguments: Routes.settingsByScanArg));
    await tester.pumpAndSettle();
    expect(find.text('Session info'), findsOneWidget);
  });

  test('the old dark switch carries over to the new appearance choice',
      () async {
    await LocalPrefs.setDarkTheme(true);
    themeService.restore();
    expect(themeService.mode, ThemeMode.dark);
    themeService.setMode(ThemeMode.system);
    themeService.restore();
    expect(themeService.mode, ThemeMode.system);
  });
}
