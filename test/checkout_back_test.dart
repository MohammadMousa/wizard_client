import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/product.dart';
import 'package:wizard_client/router/app_router.dart';
import 'package:wizard_client/screens/checkout_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';

void main() {
  testWidgets('back is ignored while the order is placed, and works after',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    authService.token = 't';
    addTearDown(() => authService.token = null);
    storeConfigService.applySessionStore(1);

    final created = Completer<void>();
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((req) async {
          final path = req.url.path;
          if (path == '/api/addresses') return http.Response('[]', 200);
          if (path == '/api/orders/quote') {
            return http.Response(
                jsonEncode(
                    {'subtotal': 1, 'tax': 0, 'total': 1, 'items': []}),
                200);
          }
          await created.future;
          return http.Response(
              jsonEncode(
                  {'orderId': 'o1', 'status': 'CREATED', 'total': 1}),
              200);
        }));
    final flow = OrderFlowController(api);
    flow.addProduct(const Product(
        id: 1, barcode: '1', name: {'en': 'A'}, price: 1, active: true));

    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: flow),
        ChangeNotifierProvider.value(value: storeConfigService),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('home')),
        onGenerateRoute: (s) => MaterialPageRoute(
            settings: s,
            builder: (_) => s.name == Routes.checkout
                ? const CheckoutScreen()
                : Scaffold(
                    appBar: AppBar(), body: Text('page ${s.name}'))),
      ),
    ));
    navigator.currentState!.pushNamed(Routes.checkout);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Place order'));
    await tester.pump();
    await navigator.currentState!.maybePop();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CheckoutScreen), findsOneWidget);

    created.complete();
    await tester.pumpAndSettle();
    expect(find.text('page ${Routes.invoice}'), findsOneWidget);
    expect(flow.ordersPlaced, 1);

    await navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
