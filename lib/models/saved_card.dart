/// A card the customer saved with the shop's card provider (Stripe). Only
/// what is safe to show: the provider keeps the card itself.
class SavedCard {
  final String id;
  final String brand;
  final String last4;
  final int? expMonth;
  final int? expYear;

  const SavedCard({
    required this.id,
    required this.brand,
    required this.last4,
    this.expMonth,
    this.expYear,
  });

  /// "Visa", "Mastercard", ...; "Card" when the brand is unknown.
  String get brandName {
    switch (brand.toLowerCase()) {
      case '':
      case 'unknown':
        return 'Card';
      case 'amex':
        return 'American Express';
      case 'mastercard':
        return 'Mastercard';
      default:
        return brand[0].toUpperCase() + brand.substring(1);
    }
  }

  /// "12/27", or '' when the card has no expiry.
  String get expiry => expMonth == null || expYear == null
      ? ''
      : '${expMonth.toString().padLeft(2, '0')}/${(expYear! % 100).toString().padLeft(2, '0')}';

  factory SavedCard.fromJson(Map<String, dynamic> json) => SavedCard(
        id: '${json['id']}',
        brand: json['brand'] as String? ?? '',
        last4: json['last4'] as String? ?? '',
        expMonth: (json['expMonth'] as num?)?.toInt(),
        expYear: (json['expYear'] as num?)?.toInt(),
      );
}
