import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/saved_card.dart';
import 'package:wizard_client/screens/cards_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';

final calls = <String>[];
Map? sessionBody;

ApiClient server({List<Map<String, dynamic>> cards = const []}) => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/payment-session')) {
        sessionBody = jsonDecode(req.body) as Map;
        return http.Response(jsonEncode({'redirectUrl': 'https://pay'}), 200);
      }
      if (req.method == 'GET') return http.Response(jsonEncode(cards), 200);
      return http.Response('', 204);
    }));

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    calls.clear();
    sessionBody = null;
    authService.token = 't';
  });
  tearDown(() => authService.token = null);

  test('a card shows its brand and short expiry', () {
    final c = SavedCard.fromJson({
      'id': 'pm_1',
      'brand': 'visa',
      'last4': '4242',
      'expMonth': 3,
      'expYear': 2027
    });
    expect(c.brandName, 'Visa');
    expect(c.expiry, '03/27');
  });

  test('the card session asks to save only when told', () async {
    final api = server();
    await api.createPaymentSession('o', provider: 'stripe', providerMode: 'REDIRECT');
    expect(sessionBody!.containsKey('saveCard'), isFalse);
    await api.createPaymentSession('o',
        provider: 'stripe', providerMode: 'REDIRECT', saveCard: true);
    expect(sessionBody!['saveCard'], isTrue);
  });

  testWidgets('cards are listed and one can be removed', (tester) async {
    final api = server(cards: [
      {'id': 'pm_1', 'brand': 'visa', 'last4': '4242', 'expMonth': 12, 'expYear': 2027}
    ]);
    await tester.pumpWidget(Provider.value(
      value: api,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CardsScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('4242'), findsOneWidget);
    expect(find.textContaining('12/27'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove card'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /api/profile/cards/pm_1'));
    expect(find.textContaining('4242'), findsNothing);
    expect(find.textContaining('No saved cards'), findsOneWidget);
  });
}
