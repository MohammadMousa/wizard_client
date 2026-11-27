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
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/store_config_service.dart';
import 'package:wizard_client/utils/phone.dart';
import 'package:wizard_client/widgets/phone_sign_in.dart';

/// A Wizard server whose right code is 123456. [known]: it can already send
/// this number its code; otherwise it answers with the bot's link.
class FakeServer {
  final bool offered;
  final bool known;
  final bool expired;
  final starts = <Map>[];
  final verifies = <Map>[];
  FakeServer({this.offered = true, this.known = false, this.expired = false});

  ApiClient get api => ApiClient(
      baseUrl: 'http://x',
      httpClient: MockClient((req) async {
        http.Response answer(int status, Object body) =>
            http.Response(jsonEncode(body), status);
        switch (req.url.path) {
          case '/api/public/deployment':
            return answer(200, {'telegramSignIn': offered});
          case '/api/auth/telegram/start':
            starts.add(jsonDecode(req.body) as Map);
            return answer(200, {
              'requestId': 'req-1',
              if (known) 'codeSent': true,
              if (!known) 'botLink': 'https://t.me/shop_bot?start=abc',
            });
          case '/api/auth/telegram/verify':
            final body = jsonDecode(req.body) as Map;
            verifies.add(body);
            if (expired) {
              return answer(410, {'error': 'CODE_EXPIRED', 'message': 'x'});
            }
            if (body['code'] != '123456') {
              return answer(401,
                  {'error': 'CODE_WRONG', 'message': 'x', 'attemptsLeft': 4});
            }
            return answer(200, {
              'token': 't',
              'userId': 9,
              'username': 'tg-abc',
              'storeId': 1,
              'permissions': []
            });
          default:
            return answer(404, {'message': 'nope'});
        }
      }));
}

Widget app(ApiClient api, Widget screen) => Provider.value(
      value: api,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        onGenerateInitialRoutes: (_) => [
          MaterialPageRoute(
              settings: const RouteSettings(
                  name: '/signin', arguments: Routes.checkout),
              builder: (_) => screen)
        ],
        onGenerateRoute: (s) => MaterialPageRoute(
            settings: s, builder: (_) => Scaffold(body: Text('page ${s.name}'))),
      ),
    );

Widget phoneStep(List<Uri> opened) => Scaffold(
    body: SingleChildScrollView(
        child: PhoneSignIn(
            channels: const [SignInChannel.telegram],
            openLink: (u) async {
              opened.add(u);
              return true;
            })));

final _phoneField = find.byKey(const ValueKey('phone'));
final _codeField = find.byKey(const ValueKey('code'));

void main() {
  // No device-details lookup here: that plugin never answers in tests.
  final platform = TargetPlatformVariant.only(TargetPlatform.fuchsia);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    storeConfigService.applySessionStore(1, currency: 'EGP');
  });

  testWidgets('sign-in asks for a phone number only; five taps on the icon '
      'show username and password', (tester) async {
    await tester.pumpWidget(app(FakeServer().api, const LoginScreen()));
    await tester.pumpAndSettle();
    expect(_phoneField, findsOneWidget);
    expect(find.text('Username'), findsNothing);
    expect(find.text('Password'), findsNothing);
    expect(find.text('New here? Create an account'), findsNothing);
    // One way to get a code: nothing to choose.
    expect(find.byType(SegmentedButton<SignInChannel>), findsNothing);

    final icon = find.byKey(const ValueKey('signInIcon'));
    for (var i = 0; i < 4; i++) {
      await tester.tap(icon);
    }
    await tester.pump();
    expect(find.text('Username'), findsNothing);
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(_phoneField, findsNothing);
  });

  testWidgets('where no code is offered, the password form is the way in',
      (tester) async {
    await tester
        .pumpWidget(app(FakeServer(offered: false).api, const LoginScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(_phoneField, findsNothing);
  });

  testWidgets('first time: the number, then the bot, then the code',
      (tester) async {
    final server = FakeServer();
    final opened = <Uri>[];
    await tester.pumpWidget(app(server.api, phoneStep(opened)));

    await tester.enterText(_phoneField, '12');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(server.starts, isEmpty);

    await tester.enterText(_phoneField, '010 1234 5678');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(server.starts.single, {'phone': '+201012345678', 'language': 'en'});
    expect(opened.single.toString(), 'https://t.me/shop_bot?start=abc');
    expect(find.text('Open Telegram'), findsOneWidget);

    await tester.enterText(_codeField, '000000');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('That code is not right. 4 attempts left.'),
        findsOneWidget);

    await tester.enterText(_codeField, '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('page ${Routes.checkout}'), findsOneWidget);
    expect((server.verifies.last['sessionProperties'] as Map)['mode'],
        'NORMAL');
    expect(authService.token, 't');
  }, variant: platform);

  testWidgets('a number the server knows gets its code with no bot step',
      (tester) async {
    final opened = <Uri>[];
    await tester
        .pumpWidget(app(FakeServer(known: true).api, phoneStep(opened)));
    await tester.enterText(_phoneField, '01012345678');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('Open Telegram'), findsNothing);
    expect(find.textContaining('We sent a 6-digit code'), findsOneWidget);
    await tester.tap(find.text('Change number'));
    await tester.pumpAndSettle();
    expect(_phoneField, findsOneWidget);
  }, variant: platform);

  testWidgets('an expired code goes back to the number', (tester) async {
    await tester
        .pumpWidget(app(FakeServer(expired: true).api, phoneStep([])));
    await tester.enterText(_phoneField, '01012345678');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(_codeField, '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(_phoneField, findsOneWidget);
    expect(find.text('This sign-in has expired. Start again.'), findsOneWidget);
  }, variant: platform);

  test('numbers are written the international way', () {
    expect(internationalNumber('01012345678', '+20'), '+201012345678');
    expect(internationalNumber('+966 50 123 4567', '+20'), '+966501234567');
    expect(internationalNumber('00201012345678', '+966'), '+201012345678');
    expect(internationalNumber('٠١٠١٢٣٤٥٦٧٨', '+20'), '+201012345678');
    expect(internationalNumber('abc', '+20'), isNull);
  });
}
