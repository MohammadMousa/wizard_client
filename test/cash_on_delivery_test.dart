import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/screens/invoice_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';

var chosen = false;
var codOff = false;
final paths = <String>[];

ApiClient server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      paths.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/payment-methods')) {
        return http.Response(
            jsonEncode([
              {
                'id': 1,
                'key': 'stripe',
                'displayName': {'en': 'Card online'},
                'provider': 'REDIRECT'
              },
              {
                'id': 2,
                'key': 'cash_on_delivery',
                'displayName': {'en': 'Cash on delivery'},
                'provider': 'COD'
              }
            ]),
            200);
      }
      if (req.url.path.endsWith('/cash-on-delivery')) {
        if (codOff) {
          return http.Response(
              jsonEncode({'error': 'COD_NOT_AVAILABLE', 'message': 'off'}),
              400);
        }
        chosen = true;
        return http.Response(
            jsonEncode({
              'orderId': 'order-0001',
              'status': 'CREATED',
              'cashOnDelivery': true
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'orderId': 'order-0001',
            'status': 'CREATED',
            'total': 10,
            'items': [],
            'cashOnDelivery': chosen
          }),
          200);
    }));

Future<void> open(WidgetTester tester) async {
  final api = server();
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider.value(value: api),
      ChangeNotifierProvider(create: (_) => OrderFlowController(api)),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: InvoiceScreen(orderId: 'order-0001'),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Cash on delivery'));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    storeConfigService.applySessionStore(1);
    chosen = false;
    codOff = false;
    paths.clear();
  });

  testWidgets('choosing cash on delivery places the order unpaid',
      (tester) async {
    await open(tester);
    await tester.tap(find.text('Cash on delivery'));
    await tester.pumpAndSettle();
    expect(paths, contains('POST /api/orders/order-0001/cash-on-delivery'));
    expect(find.text('Order placed'), findsOneWidget);
    expect(find.text('Pay on delivery'), findsWidgets);
    // No more payment choices, and it is not shown as paid.
    expect(find.text('Card online'), findsNothing);
    expect(find.text('Paid'), findsNothing);
  });

  testWidgets('a shop that switched it off says so', (tester) async {
    codOff = true;
    await open(tester);
    await tester.tap(find.text('Cash on delivery'));
    await tester.pumpAndSettle();
    expect(find.text('Cash on delivery is not available for this shop.'),
        findsOneWidget);
    expect(find.text('Card online'), findsOneWidget);
  });
}
