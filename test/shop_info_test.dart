import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/utils/shop_info.dart';

ApiClient server(String body) => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((_) async => http.Response(body, 200)));

Future<void> run(WidgetTester tester, ApiClient api,
    Future<void> Function(BuildContext) action) async {
  await tester.pumpWidget(Provider.value(
    value: api,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => action(c), child: const Text('go')))),
    ),
  ));
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

void main() {
  test('a published page gets the server address; others are absent', () async {
    final api = server(
        '{"items":[{"key":"FAQ","url":"/resource/a/pages/FAQ_en.html"}]}');
    expect(await api.shopPageUrl('FAQ', lang: 'en'),
        Uri.parse('http://x/resource/a/pages/FAQ_en.html'));
    expect(await api.shopPageUrl('TERMS_OF_USE', lang: 'en'), isNull);
  });

  testWidgets('a page the company has not published says so', (tester) async {
    await run(tester, server('{"items":[]}'),
        (c) => openShopPage(c, ShopPage.terms, 'Terms'));
    expect(find.text('Not available yet'), findsOneWidget);
  });

  testWidgets('only the filled-in ways to reach the shop are offered',
      (tester) async {
    await run(
        tester,
        server('{"supportPhone":"+966 50 000 0000","supportWhatsapp":null,'
            '"supportEmail":""}'),
        showSupportContact);
    expect(find.text('Call us'), findsOneWidget);
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('Email'), findsNothing);
  });
}
