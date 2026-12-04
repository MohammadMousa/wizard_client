import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../utils/money.dart';

/// A price as the design writes it: a bold figure and a small currency.
class PriceText extends StatelessWidget {
  final double amount;
  final String? currency;
  final double size;

  /// Extra words after the currency, such as "VAT included".
  final String? note;

  const PriceText(this.amount, this.currency,
      {super.key, this.size = 16, this.note});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final riyal = currency?.toUpperCase() == 'SAR';
    // The riyal sign is part of the figure (same size and colour, one
    // left-to-right unit); a currency code stays small beside it.
    final figure = riyal
        ? formatMoney(amount, currency)
        : amount.toStringAsFixed(2);
    final small = [
      if (!riyal && currencyLabel(currency).isNotEmpty) currencyLabel(currency),
      if (note != null) note!,
    ].join(', ');
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: figure, style: Brand.display(context, size: size)),
        if (small.isNotEmpty)
          TextSpan(
              text: ' $small',
              style: TextStyle(
                  fontSize: size > 20 ? 13 : 11,
                  fontWeight: FontWeight.w500,
                  color: c.ink2)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
