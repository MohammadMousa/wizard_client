import 'package:flutter_test/flutter_test.dart';
import 'package:wizard_client/models/cart_item.dart';
import 'package:wizard_client/models/product.dart';
import 'package:wizard_client/models/quote.dart';

void main() {
  test('product reads active units and the scanned unit', () {
    final p = Product.fromJson({
      'id': 1,
      'barcode': 'b',
      'price': 2,
      'units': [
        {'id': 5, 'name': 'Box', 'nameAr': 'علبة', 'factor': 6, 'priceWithVat': 12.0, 'active': true},
        {'id': 6, 'name': 'Old', 'factor': 3, 'active': false},
      ],
      'scannedUnit': {'id': 5},
    });
    expect(p.units.map((u) => u.id), [5]);
    expect(p.units.first.name['ar'], 'علبة');
    expect(p.scannedUnitId, 5);
  });

  test('a unit line is sent with its unit and shows the unit on the order', () {
    final item = CartItem(
        productId: 1, name: const {}, quantity: 2, unitId: 5);
    expect(item.toOrderLine(), {'productId': 1, 'quantity': 2, 'unitId': 5});
    final line = QuoteLine.fromJson({
      'productId': 1,
      'quantity': 12,
      'unitPrice': 2,
      'lineTotal': 24,
      'unit': {'id': 5, 'name': 'Box', 'nameAr': '', 'quantity': 2, 'factor': 6},
    });
    expect(line.unitQuantity, 2);
    expect(line.unitName!['ar'], 'Box');
  });
}
