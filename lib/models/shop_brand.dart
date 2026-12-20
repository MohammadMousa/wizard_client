/// What GET /api/public/brand says about the shop.
typedef ShopBrand = ({
  Map<String, dynamic> name,
  String? logoUrl,
  bool takingOrders,
  String? themeKey,
});
