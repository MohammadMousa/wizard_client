import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The receipt's dashed line.
class DashedRule extends StatelessWidget {
  const DashedRule({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 2,
        width: double.infinity,
        child: CustomPaint(painter: _Dashes(WizardColors.of(context).rule)),
      );
}

class _Dashes extends CustomPainter {
  final Color color;
  const _Dashes(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 1), Offset(x + 6, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}
