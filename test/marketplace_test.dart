import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/config/app_config.dart';
import 'package:wizard_client/l10n/generated/app_localizations.dart';
import 'package:wizard_client/models/cart_item.dart';
import 'package:wizard_client/models/marketplace_company.dart';
import 'package:wizard_client/screens/marketplace_home_screen.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/locale_service.dart';
import 'package:wizard_client/state/marketplace_service.dart';
import 'package:wizard_client/state/order_flow_controller.dart';
import 'package:wizard_client/state/store_config_service.dart';

void main() {
  group('company list', companyList);
  group('marketplace flow', marketplaceFlow);
}

void companyList() {
  test('a company is read with both names and a full logo address', () {
    final c = MarketplaceCompany.fromJson({
      'companyCode': 'sunbula-bakery',
      'name': 'Sunbula Bakery',
      'nameEn': 'Sunbula Bakery',
      'nameAr': 'مخابز السنبلة',
      'logoUrl': '/api/public/brand/logo?companyCode=sunbula-bakery',
    }, (p) => 'http://host:8090$p');
    expect(c.code, 'sunbula-bakery');
    expect(c.name['ar'], 'مخابز السنبلة');
    expect(c.name['en'], 'Sunbula Bakery');
    expect(c.logoUrl,
        'http://host:8090/api/public/brand/logo?companyCode=sunbula-bakery');
  });

  test('a missing language falls back to the plain name; no logo is null', () {
    final c = MarketplaceCompany.fromJson(
        {'companyCode': 'x', 'name': 'Shop X', 'logoUrl': ''}, (p) => p);
    expect(c.name['ar'], 'Shop X');
    expect(c.logoUrl, isNull);
  });

  test('choosing a company at runtime sets the code the app sends', () {
    AppConfig.setCompanyCode('diwan-coffee');
    expect(AppConfig.companyCode, 'diwan-coffee');
    AppConfig.setCompanyCode('');
    expect(AppConfig.companyCode, '');
  });
}

const _sunbula = MarketplaceCompany(
    code: 'sunbula-bakery',
    name: {'en': 'Sunbula Bakery', 'ar': 'مخابز السنبلة'});
const _diwan = MarketplaceCompany(
    code: 'diwan-coffee', name: {'en': 'Diwan Coffee', 'ar': 'مقهى الديوان'});

final _seen = <Uri>[];

ApiClient _server() => ApiClient(
    baseUrl: 'http://x',
    httpClient: MockClient((req) async {
      _seen.add(req.url);
      final code = req.url.queryParameters['companyCode'];
      switch (req.url.path) {
        case '/api/stores':
          return http.Response(
              jsonEncode([
                {
                  'id': code == 'diwan-coffee' ? 20 : 10,
                  'name': 'main',
                  'displayName': {'en': 'Main', 'ar': 'الرئيسي'},
                  'currency': 'SAR'
                }
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        case '/api/public/brand':
          return http.Response(
              jsonEncode({'nameEn': 'x', 'takingOrders': true}), 200);
        case '/api/config':
          return http.Response('{}', 200);
        default:
          return http.Response('{}', 200);
      }
    }));

void marketplaceFlow() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalPrefs.init();
    AppConfig.marketplaceForTest = true;
    AppConfig.setCompanyCode('');
    _seen.clear();
  });
  tearDown(() {
    AppConfig.marketplaceForTest = false;
    AppConfig.setCompanyCode('');
    marketplaceService.companies = const [];
  });

  test('picking a company opens its branch and clears the old cart', () async {
    final api = _server();
    final flow = OrderFlowController(api);
    await marketplaceService.select(api, flow, _sunbula);
    expect(AppConfig.companyCode, 'sunbula-bakery');
    expect(storeConfigService.storeId, 10);
    expect(LocalPrefs.marketplaceCompany, 'sunbula-bakery');

    flow.cart
        .add(CartItem(productId: 1, name: const {'en': 'Bread'}, quantity: 2));
    await marketplaceService.select(api, flow, _diwan);
    expect(flow.cart, isEmpty);
    expect(AppConfig.companyCode, 'diwan-coffee');
    expect(storeConfigService.storeId, 20);
    // The branch list was asked for the new company.
    expect(
        _seen.any((u) =>
            u.path == '/api/stores' &&
            u.queryParameters['companyCode'] == 'diwan-coffee'),
        isTrue);
  });

  test('the shop look stays Wizard\'s own', () async {
    final api = _server();
    await marketplaceService.select(api, OrderFlowController(api), _sunbula);
    expect(storeConfigService.themeKey, isNull);
    expect(storeConfigService.shopName('ar'), isEmpty);
  });

  testWidgets('the first screen lists the companies in Arabic; a tap opens one',
      (tester) async {
    final api = _server();
    marketplaceService.companies = const [_sunbula, _diwan];
    localeService.setLocale(const Locale('ar'), persist: false);
    addTearDown(
        () => localeService.setLocale(const Locale('en'), persist: false));
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider(create: (_) => OrderFlowController(api)),
        ChangeNotifierProvider.value(value: marketplaceService),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const MarketplaceHomeScreen(),
      ),
    ));
    await tester.pump();
    expect(find.text('مخابز السنبلة'), findsOneWidget);
    expect(find.text('مقهى الديوان'), findsOneWidget);
    expect(find.text('اختر متجرًا'), findsOneWidget);

    await tester.tap(find.text('مقهى الديوان'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(AppConfig.companyCode, 'diwan-coffee');
  });
}
