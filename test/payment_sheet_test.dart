import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/screens/invoice_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';

/// The addresses the sheet asked the web view to open.
final opened = <Uri>[];

class _Platform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _View(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      opened.add(params.uri);
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {}
  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback callback) async {}
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const Text('provider page');
}

var status = 'CREATED';

ApiClient server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      final Object body;
      if (req.url.path.endsWith('/payment-session')) {
        body = {'redirectUrl': 'https://pay.example/session'};
      } else if (req.url.path.endsWith('/payment-methods')) {
        body = [
          {
            'id': 1,
            'key': 'stripe',
            'displayName': {'en': 'Card online'},
            'provider': 'REDIRECT'
          }
        ];
      } else {
        body = {'orderId': 'order-0001', 'status': status, 'total': 10, 'items': []};
      }
      return http.Response(jsonEncode(body), 200);
    }));

Future<void> openSheet(WidgetTester tester) async {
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
  await tester.ensureVisible(find.text('Card online'));
  await tester.tap(find.text('Card online'));
  // The waiting view spins forever, so settle by time instead.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.text('Secure payment'), findsOneWidget);
  expect(opened.single, Uri.parse('https://pay.example/session'));
}

Future<void> wait(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    storeConfigService.applySessionStore(1);
    WebViewPlatform.instance = _Platform();
    status = 'CREATED';
    opened.clear();
  });

  testWidgets('the sheet closes by itself once the order is paid',
      (tester) async {
    await openSheet(tester);
    status = 'PAID';
    await wait(tester);
    expect(find.text('Secure payment'), findsNothing);
    // Only the sheet closed: the invoice is still there, now paid.
    expect(find.byType(InvoiceScreen), findsOneWidget);
    expect(find.text('Card online'), findsNothing);
  });

  testWidgets('closing the sheet unpaid goes back to the invoice',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.byIcon(Icons.close));
    await wait(tester);
    expect(find.text('Secure payment'), findsNothing);
    expect(find.text('Card online'), findsOneWidget);
  });

  testWidgets('closing the sheet just after paying shows the order paid',
      (tester) async {
    await openSheet(tester);
    status = 'PAID';
    await tester.tap(find.byIcon(Icons.close));
    await wait(tester);
    expect(find.byType(InvoiceScreen), findsOneWidget);
    expect(find.text('Card online'), findsNothing);
  });
}
