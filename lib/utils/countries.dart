/// The countries offered on an address, with their names in both languages.
const countryNames = <String, (String, String)>{
  'EG': ('Egypt', 'مصر'),
  'SA': ('Saudi Arabia', 'السعودية'),
  'AE': ('United Arab Emirates', 'الإمارات'),
  'KW': ('Kuwait', 'الكويت'),
  'QA': ('Qatar', 'قطر'),
  'BH': ('Bahrain', 'البحرين'),
  'OM': ('Oman', 'عُمان'),
  'JO': ('Jordan', 'الأردن'),
};

/// The name of [code], or the code itself for a country not listed.
String countryName(String code, String languageCode) {
  final names = countryNames[code];
  if (names == null) return code;
  return languageCode == 'ar' ? names.$2 : names.$1;
}

const _byCurrency = {
  'EGP': 'EG',
  'SAR': 'SA',
  'AED': 'AE',
  'KWD': 'KW',
  'QAR': 'QA',
  'BHD': 'BH',
  'OMR': 'OM',
  'JOD': 'JO',
};

/// The country that uses [currency], or empty when that does not name one.
String countryOfCurrency(String? currency) =>
    _byCurrency[currency?.toUpperCase()] ?? '';
