import '../state/locale_service.dart';

/// The Saudi Riyal sign (U+20C1). The bundled "Saudi Riyal" font draws it
/// (Brand.riyalFont, last in every text fallback), so it looks the same on
/// web, Android and iOS, takes the text colour and sits at the number's size.
const riyalSign = '\u20C1';

const _lri = '\u2066'; // left-to-right isolate
const _pdi = '\u2069'; // end of isolate
const _nbsp = '\u00A0';

/// How a currency is written after an amount: the riyal sign for SAR in
/// both languages; other currencies in the app's language. Unknown
/// currencies keep their code.
String currencyLabel(String? currency) {
  if (currency == null || currency.isEmpty) return '';
  final arabic = localeService.locale.languageCode == 'ar';
  switch (currency.toUpperCase()) {
    case 'SAR':
      return riyalSign;
    case 'EGP':
      return arabic ? 'ج.م' : 'EGP';
    case 'AED':
      return arabic ? 'د.إ' : 'AED';
    default:
      return currency.toUpperCase();
  }
}

/// One money format for the whole app: the amount with two decimals, then
/// the currency, kept together as one left-to-right unit so an Arabic line
/// never splits or reorders them. A sign ("-") goes before it: "-1.90 ⃁".
String formatMoney(double amount, String? currency, {String sign = ''}) {
  final label = currencyLabel(currency);
  final s = '$sign${amount.toStringAsFixed(2)}';
  return label.isEmpty ? '$_lri$s$_pdi' : '$_lri$s$_nbsp$label$_pdi';
}
