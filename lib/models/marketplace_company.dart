/// One company in the marketplace list.
class MarketplaceCompany {
  final String code;
  final Map<String, dynamic> name;
  final String? logoUrl;

  const MarketplaceCompany(
      {required this.code, required this.name, this.logoUrl});

  /// [absolute] turns the logo path the server gives into a full address.
  factory MarketplaceCompany.fromJson(
      Map<String, dynamic> json, String Function(String path) absolute) {
    String text(String key) => (json[key] as String?)?.trim() ?? '';
    final fallback = text('name');
    final en = text('nameEn').isNotEmpty ? text('nameEn') : fallback;
    final ar = text('nameAr').isNotEmpty ? text('nameAr') : fallback;
    final logo = text('logoUrl');
    return MarketplaceCompany(
      code: text('companyCode'),
      name: {
        if (en.isNotEmpty) 'en': en,
        if (ar.isNotEmpty) 'ar': ar,
      },
      logoUrl: logo.isEmpty
          ? null
          : logo.startsWith('http')
              ? logo
              : absolute(logo),
    );
  }
}
