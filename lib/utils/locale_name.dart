/// Extracts a locale-aware display name from a bilingual JSON map
/// e.g. {"ar": "منتج", "en": "Product"}.
/// Falls back to 'en', then the first non-empty value, then ''.
String localeName(Map<String, dynamic>? nameMap, String languageCode) {
  if (nameMap == null || nameMap.isEmpty) return '';
  final localized = nameMap[languageCode];
  if (localized is String && localized.isNotEmpty) return localized;
  final en = nameMap['en'];
  if (en is String && en.isNotEmpty) return en;
  for (final v in nameMap.values) {
    if (v is String && v.isNotEmpty) return v;
  }
  return '';
}

/// The label of a line's offer: its name when the name is written in the
/// app's language (Arabic letters for Arabic, none for English), otherwise
/// [fallback], so a screen never mixes the two languages.
String offerLabel(String? offerName, String languageCode, String fallback) {
  final name = offerName?.trim() ?? '';
  if (name.isEmpty) return fallback;
  final arabicName = RegExp(r'[\u0600-\u06FF]').hasMatch(name);
  return arabicName == (languageCode == 'ar') ? name : fallback;
}
