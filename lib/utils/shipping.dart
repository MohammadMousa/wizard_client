import '../models/address.dart';

/// The method the checkout works with: the customer's choice while it can be
/// chosen, else the first one that can. Null when none can.
ShippingOption? effectiveShipping(
    List<ShippingOption> options, String? chosen) {
  final picked = options.where((o) => o.method == chosen).firstOrNull;
  if (picked != null && picked.selectable) return picked;
  return options.where((o) => o.selectable).firstOrNull;
}
