import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The design's rounded stepper: minus, the count, plus on a soft plum pill.
class QuantityStepper extends StatelessWidget {
  final int qty;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;
  final double height;
  final bool fullWidth;

  const QuantityStepper({
    super.key,
    required this.qty,
    required this.onAdd,
    required this.onRemove,
    this.height = 44,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    Widget button(IconData icon, VoidCallback? onTap) => InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: height - 4,
            height: height - 4,
            child: Icon(icon, size: 20, color: onTap == null ? c.ink3 : c.ink),
          ),
        );
    // A number control, not reading text: minus stays left in Arabic too.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: Color.alphaBlend(c.plum2.withValues(alpha: 0.14), c.sheet),
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              button(Icons.remove, onRemove),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 24),
                child: Text('$qty',
                    textAlign: TextAlign.center,
                    style: Brand.display(context, size: 15)),
              ),
              button(Icons.add, onAdd),
            ],
          ),
        ),
      ),
    );
  }
}
