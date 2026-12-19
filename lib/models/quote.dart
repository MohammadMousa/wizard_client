import 'address.dart';

/// The name in the app's language: the Arabic name in Arabic when the
/// server has one, otherwise the main (English) name.
String _named(String name, String? nameAr, String languageCode) =>
    languageCode == 'ar' && (nameAr?.trim().isNotEmpty ?? false)
        ? nameAr!.trim()
        : name;

String? _optional(dynamic v) => v?.toString();

/// An offer the server applied: its id and display name (optional Arabic).
class AppliedOffer {
  final int id;
  final String name;
  final String? nameAr;

  const AppliedOffer({required this.id, required this.name, this.nameAr});

  String nameIn(String languageCode) => _named(name, nameAr, languageCode);

  static AppliedOffer? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    if (id is! num) return null;
    return AppliedOffer(
        id: id.toInt(),
        name: (json['name'] ?? '').toString(),
        nameAr: _optional(json['nameAr']));
  }
}

/// The coupon the server applied: its code, name and its own share of the
/// discount (already included in the order's total discount).
class AppliedCoupon {
  final String code;
  final String name;
  final String? nameAr;
  final double discountAmount;

  const AppliedCoupon(
      {required this.code,
      required this.name,
      this.nameAr,
      required this.discountAmount});

  String nameIn(String languageCode) => _named(name, nameAr, languageCode);

  static AppliedCoupon? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final code = json['code'];
    if (code == null) return null;
    return AppliedCoupon(
      code: code.toString(),
      name: (json['name'] ?? '').toString(),
      nameAr: _optional(json['nameAr']),
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class QuoteLine {
  final int productId;
  final Map<String, dynamic> name; // {"ar": "...", "en": "..."}
  /// Whole for pieces; may have decimals (weighed goods sold elsewhere).
  final num quantity;
  final double unitPrice;
  final double lineTotal;

  /// Server-calculated discount on this line (own offer plus its share of
  /// the invoice offer). Zero when the backend sends no offer fields.
  final double discountAmount;
  final AppliedOffer? offer;

  /// Sold in a larger unit (a box): its name and how many were bought.
  /// [quantity] stays in base units.
  final Map<String, dynamic>? unitName;
  final num? unitQuantity;

  const QuoteLine({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.discountAmount = 0.0,
    this.offer,
    this.unitName,
    this.unitQuantity,
  });

  factory QuoteLine.fromJson(Map<String, dynamic> json) => QuoteLine(
        productId: json['productId'] as int,
        name: (json['name'] as Map<String, dynamic>?) ?? {},
        quantity: json['quantity'] as num,
        unitPrice: (json['unitPrice'] as num).toDouble(),
        lineTotal: (json['lineTotal'] as num).toDouble(),
        discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
        offer: AppliedOffer.fromJson(json['offer']),
        unitName: json['unit'] is Map<String, dynamic>
            ? {
                'en': json['unit']['name'] ?? '',
                'ar': (json['unit']['nameAr'] as String?)?.isNotEmpty == true
                    ? json['unit']['nameAr']
                    : json['unit']['name'] ?? '',
              }
            : null,
        unitQuantity:
            json['unit'] is Map<String, dynamic> ? json['unit']['quantity'] as num? : null,
      );
}

class Quote {
  final double subtotal;
  final double tax;

  /// False when the company is not registered for VAT: no tax is shown.
  final bool vatEnabled;
  final double total;
  final List<QuoteLine> items;

  /// Total discount from all offers, and the invoice-level offer if any.
  /// On the same basis as the line prices (with VAT unless the company
  /// shows prices without it), unlike [subtotal], which is net.
  final double discountAmount;

  /// The lines before any discount, on the same basis as the shop's prices.
  /// Shown as the subtotal so that subtotal, discount and total add up:
  /// itemsTotal - discountAmount (+ tax when prices exclude VAT) = total.
  double get itemsTotal => items.fold(0.0, (s, l) => s + l.lineTotal);
  final AppliedOffer? invoiceOffer;
  final AppliedCoupon? coupon;

  /// Null unless this is a signed-in normal-mode session (online orders).
  final List<ShippingOption>? shippingOptions;

  const Quote({
    required this.subtotal,
    required this.tax,
    this.vatEnabled = true,
    required this.total,
    required this.items,
    this.discountAmount = 0.0,
    this.invoiceOffer,
    this.coupon,
    this.shippingOptions,
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
        subtotal: (json['subtotal'] as num).toDouble(),
        vatEnabled: json['vatEnabled'] as bool? ?? true,
        tax: (json['tax'] as num).toDouble(),
        total: (json['total'] as num).toDouble(),
        items: (json['items'] as List<dynamic>)
            .map((e) => QuoteLine.fromJson(e as Map<String, dynamic>))
            .toList(),
        discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
        invoiceOffer: AppliedOffer.fromJson(json['invoiceOffer']),
        coupon: AppliedCoupon.fromJson(json['coupon']),
        shippingOptions: (json['shippingOptions'] as List<dynamic>?)
            ?.map((e) => ShippingOption.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
