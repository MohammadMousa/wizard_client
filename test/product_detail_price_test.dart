import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/product.dart';
import 'package:wizard_client/screens/product_detail_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/catalog_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';
import 'package:wizard_client/widgets/product_detail_sheet.dart';

void main() {
  testWidgets('opening a product keeps the price the list showed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    // As Wizard answers: price without VAT, priceWithVat beside it.
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'id': 1,
              'barcode': '1',
              'name': {'en': 'Beef'},
              'price': 10.00,
              'priceWithVat': 11.40,
              'active': true,
              'tags': ['loaded'],
              'description': {'en': 'From the details'},
            }),
            200)));
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: storeConfigService),
        ChangeNotifierProvider.value(value: catalogService),
        ChangeNotifierProvider(create: (_) => OrderFlowController(api)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ProductDetailSheet(
              product: Product(
                  id: 1,
                  barcode: '1',
                  name: {'en': 'Beef'},
                  price: 11.40,
                  active: true)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('11.40', findRichText: true), findsWidgets);
    expect(find.textContaining('10.00', findRichText: true), findsNothing);
    // The details did arrive.
    expect(find.textContaining('From the details'), findsOneWidget);
  });

  testWidgets('the product screen follows the VAT setting', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    storeConfigService.setPricesExcludeVat(true);
    addTearDown(() => storeConfigService.setPricesExcludeVat(false));
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'id': 1,
              'barcode': '1',
              'name': {'en': 'Water'},
              'price': 2.00,
              'active': true,
              'units': [
                {
                  'id': 7,
                  'name': 'Box',
                  'factor': 6,
                  'priceWithVat': 13.80,
                  'priceExVat': 12.00,
                }
              ],
            }),
            200)));
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: storeConfigService),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProductDetailScreen(
            product: Product(
                id: 1,
                barcode: '1',
                name: {'en': 'Water'},
                price: 2.00,
                active: true)),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Box'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12.00'), findsNWidgets(2));
    expect(find.textContaining('13.80'), findsNothing);
  });
}
