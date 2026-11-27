import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wizard_client/models/address.dart';
import 'package:wizard_client/models/cart_item.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/api_exceptions.dart';
import 'package:wizard_client/utils/countries.dart';
import 'package:wizard_client/utils/shipping.dart';

ShippingOption option(String method, {String? reason, double? minimum}) =>
    ShippingOption.fromJson({
      'method': method,
      'available': reason == null,
      'reason': reason,
      'minimumAmount': minimum,
    });

void main() {
  test('with pickup off, delivery is chosen even if pickup was', () {
    final options = [
      option('PICKUP', reason: 'DISABLED'),
      option('FREE_SHIPPING', reason: 'ADDRESS_REQUIRED'),
    ];
    expect(options.first.switchedOff, isTrue);
    expect(effectiveShipping(options, 'PICKUP')!.method, 'FREE_SHIPPING');
  });

  test('below the minimum, pickup is used and the amount is known', () {
    final options = [
      option('PICKUP'),
      option('FREE_SHIPPING', reason: 'BELOW_MINIMUM', minimum: 150),
    ];
    expect(effectiveShipping(options, 'FREE_SHIPPING')!.method, 'PICKUP');
    expect(options.last.minimumAmount, 150);
  });

  test('nothing can be chosen', () {
    expect(
        effectiveShipping([
          option('PICKUP', reason: 'DISABLED'),
          option('FREE_SHIPPING', reason: 'LOCATION_NOT_COVERED'),
        ], null),
        isNull);
  });

  test('a refused order says why', () async {
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'error': 'SHIPPING_NOT_AVAILABLE',
              'message': 'x',
              'reason': 'BELOW_MINIMUM',
              'minimumAmount': 150,
            }),
            422)));
    await expectLater(
        api.createOrder('id', [CartItem(productId: 1, name: {}, quantity: 1)]),
        throwsA(isA<ShippingNotAvailableException>()
            .having((e) => e.reason, 'reason', 'BELOW_MINIMUM')
            .having((e) => e.minimumAmount, 'minimum', 150)));
  });

  test('an address saved without a country is read and sent as none', () {
    final address = Address.fromJson(
        {'id': 1, 'phone': '1', 'streetName': 's', 'city': 'c', 'countryCode': null});
    expect(address.countryCode, '');
    expect(address.toJson()['countryCode'], isNull);
  });

  test('a new address starts on the country of the branch currency', () {
    expect(countryOfCurrency('EGP'), 'EG');
    expect(countryOfCurrency('sar'), 'SA');
    expect(countryOfCurrency('USD'), '');
    expect(countryName('EG', 'ar'), 'مصر');
  });
}
