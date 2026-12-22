/// A larger unit a product is also sold in (a box of 6). Counted in its own
/// unit: the server turns the quantity into base units itself.
class ProductUnit {
  final int id;
  final Map<String, dynamic> name;
  final double factor;
  final double? priceWithVat;
  final double? priceExVat;

  const ProductUnit({
    required this.id,
    required this.name,
    required this.factor,
    this.priceWithVat,
    this.priceExVat,
  });

  /// The price the company shows to customers, with or without VAT.
  double? shownPrice({required bool withVat}) =>
      withVat ? priceWithVat : priceExVat;

  factory ProductUnit.fromJson(Map<String, dynamic> json) => ProductUnit(
        id: json['id'] as int,
        name: {
          'en': json['name'] ?? '',
          'ar': (json['nameAr'] as String?)?.isNotEmpty == true
              ? json['nameAr']
              : json['name'] ?? '',
        },
        factor: (json['factor'] as num?)?.toDouble() ?? 1,
        priceWithVat: (json['priceWithVat'] as num?)?.toDouble(),
        priceExVat: (json['priceExVat'] as num?)?.toDouble(),
      );
}

class Product {
  final int id;
  final String barcode;
  final Map<String, dynamic> name; // {"ar": "...", "en": "..."}
  final Map<String, dynamic>? description;
  final double price;
  final bool active;

  /// Sold by weight: not orderable online until there is a rule for the final
  /// weight against the amount already paid.
  final bool soldByWeight;

  bool get orderableOnline => active && !soldByWeight;
  final int? scopeStoreId;
  final bool publicListed;
  final int? categoryId;
  final int? imageResourceId;
  /// Gallery images (additional product photos beyond the avatar).
  /// Populated from GET /api/products/{id} — empty on list responses.
  final List<int> imageResourceIds;
  /// Free-form tags. Populated from GET /api/products/{id} — empty on list responses.
  final List<String> tags;

  /// Extra units it is sold in (active ones only); empty = base unit only.
  /// Populated from GET /api/products/{id}.
  final List<ProductUnit> units;

  /// Barcode lookups only: the unit whose own barcode was scanned.
  final int? scannedUnitId;

  const Product({
    required this.id,
    required this.barcode,
    required this.name,
    this.description,
    required this.price,
    required this.active,
    this.soldByWeight = false,
    this.scopeStoreId,
    this.publicListed = true,
    this.categoryId,
    this.imageResourceId,
    this.imageResourceIds = const [],
    this.tags = const [],
    this.units = const [],
    this.scannedUnitId,
  });

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as int,
        barcode: json['barcode'] as String,
        name: (json['name'] as Map<String, dynamic>?) ?? {},
        description: json['description'] as Map<String, dynamic>?,
        price: (json['price'] as num).toDouble(),
        active: json['active'] as bool? ?? true,
        soldByWeight: json['soldByWeight'] as bool? ?? false,
        scopeStoreId: json['scopeStoreId'] as int?,
        publicListed: json['publicListed'] as bool? ?? true,
        categoryId: json['categoryId'] as int?,
        imageResourceId: json['imageResourceId'] as int?,
        imageResourceIds: (json['imageResourceIds'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
        tags: (json['tags'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            const [],
        units: (json['units'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .where((u) => u['active'] != false)
                .map(ProductUnit.fromJson)
                .toList() ??
            const [],
        scannedUnitId:
            (json['scannedUnit'] as Map<String, dynamic>?)?['id'] as int?,
      );

  Product copyWith({
    Map<String, dynamic>? name,
    Map<String, dynamic>? description,
    double? price,
    bool? active,
    bool? publicListed,
    int? categoryId,
    int? imageResourceId,
    bool clearAvatar = false,
    List<int>? imageResourceIds,
    List<String>? tags,
  }) =>
      Product(
        id: id,
        barcode: barcode,
        name: name ?? this.name,
        description: description ?? this.description,
        price: price ?? this.price,
        active: active ?? this.active,
        soldByWeight: soldByWeight,
        scopeStoreId: scopeStoreId,
        publicListed: publicListed ?? this.publicListed,
        categoryId: categoryId ?? this.categoryId,
        imageResourceId: clearAvatar ? null : (imageResourceId ?? this.imageResourceId),
        imageResourceIds: imageResourceIds ?? this.imageResourceIds,
        tags: tags ?? this.tags,
        units: units,
      );
}
