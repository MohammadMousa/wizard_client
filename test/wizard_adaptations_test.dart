import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wizard_client/config/app_config.dart';
import 'package:wizard_client/models/cart_item.dart';
import 'package:wizard_client/models/quote.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/api_exceptions.dart';
import 'package:wizard_client/services/local_prefs.dart';
import 'package:wizard_client/state/auth_service.dart';
import 'package:wizard_client/state/store_config_service.dart';
import 'package:wizard_client/utils/locale_name.dart';

/// Records requests and answers each with the same body.
(ApiClient, List<http.Request>) fake(Object body,
    {int status = 200, String? token}) {
  final seen = <http.Request>[];
  final client = MockClient((req) async {
    seen.add(req);
    return http.Response(jsonEncode(body), status);
  });
  return (
    ApiClient(
        httpClient: client, baseUrl: 'http://x', authToken: () => token),
    seen
  );
}

const _session = {'token': 't', 'userId': 1, 'username': 'u', 'permissions': []};

void main() {
  tearDown(() => AppConfig.companyCodeForTest = '');

  test('a signed-in customer sends the token on catalog calls', () async {
    final (api, seen) = fake([], token: 'abc');
    await api.getStores();
    await api.getPaymentMethods(mode: 'NORMAL', storeId: 1);
    expect(seen.map((r) => r.headers['Authorization']),
        everyElement('Bearer abc'));
  });

  test('a signed-out customer sends no token', () async {
    final (api, seen) = fake([]);
    await api.getStores();
    expect(seen.single.headers.containsKey('Authorization'), isFalse);
  });

  test('login and register carry the configured company code', () async {
    AppConfig.companyCodeForTest = 'second-co';
    final (api, seen) = fake(_session);
    await api.login('u', 'p');
    await api.register('u', 'p');
    await api.guest();
    expect(seen.map((r) => (jsonDecode(r.body) as Map)['companyCode']),
        everyElement('second-co'));
  });

  test('without a company code none is sent', () async {
    final (api, seen) = fake(_session);
    await api.login('u', 'p');
    expect((jsonDecode(seen.single.body) as Map).containsKey('companyCode'),
        isFalse);
  });

  // The demo card payment (SIMULATED) is listed only by showcase and
  // development servers; a customer can complete it like a browser payment.
  test('only browser payments and the demo card are offered', () async {
    final (api, _) = fake([
      for (final p in ['CASH', 'SIMULATED', 'QR_LINK', 'TERMINAL', 'REDIRECT'])
        {
          'id': 1,
          'key': p.toLowerCase(),
          'displayName': {'en': p},
          'provider': p,
          'offlineCapable': false,
        }
    ]);
    final methods = await api.getPaymentMethods(mode: 'NORMAL', storeId: 1);
    expect(methods.map((m) => m.provider), ['SIMULATED', 'REDIRECT']);
  });

  test('offer and coupon names follow the language, English when no Arabic',
      () {
    final quote = Quote.fromJson({
      'subtotal': 10, 'tax': 0, 'total': 10,
      'coupon': {'code': 'C1', 'name': 'Welcome', 'nameAr': 'أهلاً', 'discountAmount': 1},
      'items': [
        {'productId': 1, 'name': {'en': 'A'}, 'quantity': 1, 'unitPrice': 5,
         'lineTotal': 5, 'offer': {'id': 1, 'name': 'Morning', 'nameAr': 'صباحي'}},
        {'productId': 2, 'name': {'en': 'B'}, 'quantity': 1, 'unitPrice': 5,
         'lineTotal': 5, 'offer': {'id': 2, 'name': 'Late', 'nameAr': null}},
      ],
    });
    expect(offerLabel(quote.items[0].offer, 'ar', 'x'), 'صباحي');
    expect(offerLabel(quote.items[0].offer, 'en', 'x'), 'Morning');
    expect(offerLabel(quote.items[1].offer, 'ar', 'x'), 'Late');
    expect(offerLabel(null, 'ar', 'x'), 'x');
    expect(quote.coupon!.nameIn('ar'), 'أهلاً');
  });

  test('a decimal quantity and a company without VAT are read', () {
    final quote = Quote.fromJson({
      'subtotal': 7.5,
      'tax': 0,
      'total': 7.5,
      'vatEnabled': false,
      'items': [
        {
          'productId': 1,
          'name': {'en': 'Cheese'},
          'quantity': 0.75,
          'unitPrice': 10,
          'lineTotal': 7.5,
        }
      ],
    });
    expect(quote.items.single.quantity, 0.75);
    expect(quote.vatEnabled, isFalse);
  });

  test('a suspended company has its own error on order creation', () async {
    final (api, _) = fake(
        {'error': 'SUBSCRIPTION_SUSPENDED', 'message': 'suspended'},
        status: 403);
    await expectLater(
        api.createOrder('id', [CartItem(productId: 1, name: {}, quantity: 1)]),
        throwsA(isA<StoreNotTakingOrdersException>()));
  });

  test('a plan without online ordering closes the shop the same way', () async {
    addTearDown(() => storeConfigService.setTakingOrders(true));
    final (api, _) = fake(
        {'error': 'FEATURE_NOT_IN_PLAN', 'feature': 'ONLINE_ORDERING'},
        status: 403);
    await expectLater(
        api.createOrder('id', [CartItem(productId: 1, name: {}, quantity: 1)]),
        throwsA(isA<StoreNotTakingOrdersException>()));
    expect(storeConfigService.takingOrders, isFalse);
  });

  test('the public brand says whether the shop takes orders, and its look',
      () async {
    AppConfig.companyCodeForTest = 'second-co';
    final (api, _) = fake({'takingOrders': false, 'themeKey': 'ocean-dark'});
    final brand = (await api.publicBrand())!;
    expect(brand.takingOrders, isFalse);
    expect(brand.themeKey, 'ocean-dark');
    // A server without the two fields: open, in Wizard's own look.
    final old = (await fake({'nameEn': 'Shop'}).$1.publicBrand())!;
    expect(old.takingOrders, isTrue);
    expect(old.themeKey, isNull);
  });

  test('a visitor names the company on the calls open to visitors', () async {
    AppConfig.companyCodeForTest = 'second-co';
    final (api, seen) = fake([]);
    await api.getStores();
    await api.getCategories(storeId: 1);
    expect(seen.map((r) => r.url.queryParameters['companyCode']),
        ['second-co', 'second-co']);
    expect(seen.last.url.queryParameters['storeId'], '1');
  });

  test('a visitor quote keeps its body and names the company', () async {
    AppConfig.companyCodeForTest = 'second-co';
    final (api, seen) =
        fake({'subtotal': 1, 'tax': 0, 'total': 1, 'items': []});
    await api.quote([CartItem(productId: 5, name: {}, quantity: 2)],
        storeId: 1);
    expect(seen.single.url.queryParameters['companyCode'], 'second-co');
    expect(jsonDecode(seen.single.body), {
      'storeId': 1,
      'items': [
        {'productId': 5, 'quantity': 2}
      ]
    });
  });

  test('a signed-in call does not name the company', () async {
    AppConfig.companyCodeForTest = 'second-co';
    final (api, seen) = fake([], token: 'abc');
    await api.getStores();
    expect(seen.single.url.queryParameters, isEmpty);
  });

  test('a coupon from a visitor asks them to sign in', () async {
    final (api, _) =
        fake({'error': 'SIGN_IN_FOR_COUPON', 'message': 'x'}, status: 403);
    await expectLater(
        api.quote([], storeId: 1, couponCode: 'A'),
        throwsA(isA<CouponRejectedException>()
            .having((e) => e.code, 'code', 'SIGN_IN_FOR_COUPON')));
  });

  test('a rejected token is reported so the app can sign out', () async {
    final expired = <String>[];
    final api = ApiClient(
        httpClient: MockClient((_) async =>
            http.Response('{"message":"Missing or invalid session"}', 401)),
        baseUrl: 'http://x',
        authToken: () => 'old',
        onSessionExpired: (t) async => expired.add(t));
    await expectLater(api.getStores(), throwsA(isA<ApiException>()));
    expect(expired, ['old']);
  });

  group('signing in', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalPrefs.init();
    });

    /// Login puts the session on branch 1; records every branch selection.
    (ApiClient, List<int>) server({required int selectStatus}) {
      final selected = <int>[];
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/api/auth/store')) {
          final id = (jsonDecode(req.body) as Map)['storeId'] as int;
          selected.add(id);
          return http.Response(
              jsonEncode({'userId': 1, 'username': 'u', 'storeId': id, 'permissions': []}),
              selectStatus);
        }
        return http.Response(
            jsonEncode({..._session, 'storeId': 1, 'defaultStoreId': 1}), 200);
      });
      return (ApiClient(httpClient: client, baseUrl: 'http://x'), selected);
    }

    test('moves the session to the branch the visitor was browsing', () async {
      final (api, selected) = server(selectStatus: 200);
      storeConfigService.applySessionStore(2);
      await authService.login(api, 'u', 'p');
      expect(selected, [2]);
      expect(authService.sessionStoreId, 2);
      expect(storeConfigService.storeId, 2);
    });

    test('shows the session branch when the browsed one is refused', () async {
      final (api, _) = server(selectStatus: 400);
      storeConfigService.applySessionStore(2);
      await authService.login(api, 'u', 'p');
      expect(storeConfigService.storeId, 1);
    });
  });
}
