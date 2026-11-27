/// Dialling codes of the countries offered on an address.
const diallingCodes = <String, String>{
  'EG': '+20',
  'SA': '+966',
  'AE': '+971',
  'KW': '+965',
  'QA': '+974',
  'BH': '+973',
  'OM': '+968',
  'JO': '+962',
};

const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

/// [typed] as an international number, or null when it cannot be one. A number
/// without "+" or "00" gets [diallingCode], and loses its leading zero.
String? internationalNumber(String typed, String diallingCode) {
  var s = typed.split('').map((ch) {
    final i = _arabicDigits.indexOf(ch);
    return i < 0 ? ch : '$i';
  }).join();
  s = s.replaceAll(RegExp(r'[\s()\-]'), '');
  if (s.startsWith('00')) s = '+${s.substring(2)}';
  if (!s.startsWith('+')) {
    s = '$diallingCode${s.replaceFirst(RegExp(r'^0+'), '')}';
  }
  return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s) ? s : null;
}
