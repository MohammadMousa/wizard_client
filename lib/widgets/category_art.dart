import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/catalog_service.dart';
import '../theme/brand.dart';
import 'product_image.dart';

/// A product's picture, or the design's category drawing on its tint. Never a
/// grey box.
class ProductThumb extends StatelessWidget {
  final int? imageResourceId;
  final int? categoryId;

  /// The drawing's width as a share of the box.
  final double glyphScale;

  const ProductThumb({
    super.key,
    required this.imageResourceId,
    required this.categoryId,
    this.glyphScale = 0.4,
  });

  @override
  Widget build(BuildContext context) {
    final style = context.watch<CatalogService>().styleOf(categoryId);
    final drawing = LayoutBuilder(builder: (context, box) {
      final side = (box.maxWidth * glyphScale)
          .clamp(0.0, box.maxHeight * 0.7)
          .toDouble();
      return Center(
        child: CustomPaint(
            size: Size.square(side), painter: _Glyph(style.kind, style.color)),
      );
    });
    return ColoredBox(
      color: Color.alphaBlend(style.color.withValues(alpha: 0.14),
          WizardColors.of(context).sheet),
      child: ProductImage(
        imageResourceId: imageResourceId,
        fit: BoxFit.cover,
        fallback: drawing,
      ),
    );
  }
}

/// The five line drawings of the design, on its 48 x 48 grid.
class _Glyph extends CustomPainter {
  final CategoryKind kind;
  final Color color;
  const _Glyph(this.kind, this.color);

  Path _path() {
    final p = Path();
    void line(double x1, double y1, double x2, double y2) => p
      ..moveTo(x1, y1)
      ..lineTo(x2, y2);
    switch (kind) {
      case CategoryKind.beverage:
        p
          ..moveTo(15, 9)
          ..lineTo(33, 9)
          ..lineTo(31.5, 39)
          ..arcToPoint(const Offset(28.5, 41.8), radius: const Radius.circular(3))
          ..lineTo(19.5, 41.8)
          ..arcToPoint(const Offset(16.5, 39), radius: const Radius.circular(3))
          ..close();
        line(14.5, 17, 33.5, 17);
        line(14, 31, 34, 31);
        line(25, 9, 28, 4);
      case CategoryKind.bakery:
        p
          ..moveTo(8, 30)
          ..cubicTo(8, 21, 15, 13, 24, 13)
          ..cubicTo(33, 13, 40, 21, 40, 30)
          ..moveTo(6, 30)
          ..lineTo(42, 30)
          ..lineTo(39, 40)
          ..lineTo(9, 40)
          ..close();
        line(18, 20, 20, 26);
        line(26, 18, 27, 25);
        line(33, 22, 31, 27);
      case CategoryKind.food:
        p
          ..moveTo(7, 20)
          ..cubicTo(7, 14, 15, 10, 24, 10)
          ..cubicTo(33, 10, 41, 14, 41, 20)
          ..close()
          ..moveTo(9, 27)
          ..cubicTo(12, 31, 15, 31, 18, 27)
          ..cubicTo(21, 31, 24, 31, 27, 27)
          ..cubicTo(30, 31, 33, 31, 36, 27)
          ..moveTo(8, 33)
          ..lineTo(40, 33)
          ..cubicTo(40, 38, 36, 41, 32, 41)
          ..lineTo(16, 41)
          ..cubicTo(12, 41, 8, 38, 8, 33)
          ..close();
      case CategoryKind.snack:
        p.moveTo(12, 8);
        for (var x = 12.0; x < 36; x += 6) {
          p
            ..lineTo(x + 3, 10.5)
            ..lineTo(x + 6, 8);
        }
        p.lineTo(36, 40);
        for (var x = 36.0; x > 12; x -= 6) {
          p
            ..lineTo(x - 3, 37.5)
            ..lineTo(x - 6, 40);
        }
        p
          ..close()
          ..addOval(Rect.fromCircle(center: const Offset(24, 24), radius: 6));
      case CategoryKind.grocery:
        p
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(12, 5, 24, 8), const Radius.circular(2.5)))
          ..moveTo(14, 13)
          ..lineTo(14, 17)
          ..cubicTo(11, 19, 10, 21, 10, 24)
          ..lineTo(10, 38)
          ..arcToPoint(const Offset(14, 42),
              radius: const Radius.circular(4), clockwise: false)
          ..lineTo(34, 42)
          ..arcToPoint(const Offset(38, 38),
              radius: const Radius.circular(4), clockwise: false)
          ..lineTo(38, 24)
          ..cubicTo(38, 21, 37, 19, 34, 17)
          ..lineTo(34, 13);
        line(16, 27, 32, 27);
        line(16, 34, 32, 34);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    canvas.drawPath(
        _path(),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Glyph old) => old.kind != kind || old.color != color;
}
