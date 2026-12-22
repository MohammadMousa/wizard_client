import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/api_exceptions.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/widgets/delete_account_dialog.dart';

http.Request? sent;

ApiClient server({required bool hasPassword, int status = 204, String? error}) =>
    ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((req) async {
          if (req.method == 'GET') {
            return http.Response(
                jsonEncode({'username': 'sara', 'hasPassword': hasPassword}),
                200);
          }
          sent = req;
          return http.Response(
              error == null ? '' : jsonEncode({'error': error, 'message': 'm'}),
              status);
        }));

Future<void> open(WidgetTester tester, ApiClient api) async {
  authService.token = 't';
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
        builder: (context) => TextButton(
            onPressed: () =>
                showDeleteAccountDialog(context, api, OrderFlowController(api)),
            child: const Text('go'))),
  ));
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    sent = null;
  });
  tearDown(() => authService.token = null);

  test('the request confirms, and carries the password only when given',
      () async {
    await server(hasPassword: true).deleteAccount('t', password: 'pw');
    expect(sent!.method, 'DELETE');
    expect(sent!.url.path, '/api/profile/account');
    expect(jsonDecode(sent!.body), {'confirm': true, 'password': 'pw'});
    await server(hasPassword: false).deleteAccount('t');
    expect(jsonDecode(sent!.body), {'confirm': true});
  });

  test('a refusal carries its code', () async {
    expect(
        () => server(hasPassword: true, status: 409, error: 'OPEN_ORDERS')
            .deleteAccount('t', password: 'pw'),
        throwsA(isA<ProfileException>()
            .having((e) => e.code, 'code', 'OPEN_ORDERS')));
  });

  testWidgets('an account with a password must type it; a wrong one is said',
      (tester) async {
    await open(tester,
        server(hasPassword: true, status: 403, error: 'PASSWORD_WRONG'));
    final delete = find.widgetWithText(FilledButton, 'Delete my account');
    expect(tester.widget<FilledButton>(delete).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'nope');
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('That password is not right.'), findsOneWidget);
    expect(authService.token, 't'); // not signed out
  });

  testWidgets('a password-less account sees no password field',
      (tester) async {
    await open(tester, server(hasPassword: false));
    expect(find.byType(TextField), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Delete my account'))
            .onPressed,
        isNotNull);
  });
}
