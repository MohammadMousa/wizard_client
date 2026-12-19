import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/product.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/locale_name.dart';
import 'category_art.dart';
import 'price_text.dart';
import 'product_detail_sheet.dart';
import 'quantity_stepper.dart';

/// A product card: the picture, the name, the price and a full-width Add that
/// becomes a stepper once it is in the cart. Tapping the card opens details.
class ProductTile extends StatelessWidget {
  final Product product;
  const ProductTile({super.key, required this.product});

  /// The card's height for a given width: a 4:3 picture over the text.
  static double heightFor(double width) => width * 0.75 + 144;

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final flow = context.watch<OrderFlowController>();
    final currency = context.watch<StoreConfigService>().storeCurrency;
    final qty = flow.cart
        .where((x) => x.productId == product.id)
        .fold<int>(0, (s, x) => s + x.quantity);
    final name = localeName(product.name, localeService.locale.languageCode);

    final Widget action;
    if (!product.orderableOnline) {
      action = Center(
        child: Text(
          product.soldByWeight
              ? l10n.soldByWeightShort
              : l10n.productDetailUnavailable,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: c.ink3),
        ),
      );
    } else if (qty > 0) {
      action = QuantityStepper(
        qty: qty,
        fullWidth: true,
        onAdd: () => flow.addProduct(product, keepUnit: true),
        onRemove: () => flow.updateQuantity(product.id, qty - 1),
      );
    } else {
      action = FilledButton.icon(
        style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size.fromHeight(44),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14))),
        onPressed: () => flow.addProduct(product, keepUnit: true),
        icon: const Icon(Icons.add, size: 18),
        label: Text(l10n.tileAdd,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      );
    }

    return Material(
      color: c.sheet,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
            color: qty > 0 ? c.saffron : c.rule, width: qty > 0 ? 2 : 1),
      ),
      child: InkWell(
        onTap: () => showProductSheet(context, product),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ProductThumb(
                  imageResourceId: product.imageResourceId,
                  categoryId: product.categoryId),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 36,
                    child: Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Brand.display(context,
                            size: 14,
                            weight: FontWeight.w600,
                            height: 1.25)),
                  ),
                  const SizedBox(height: 4),
                  PriceText(product.price, currency),
                  const SizedBox(height: 8),
                  SizedBox(height: 44, child: action),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two cards per row, as a sliver so headers can scroll with them.
class ProductSliverGrid extends StatelessWidget {
  final List<Product> products;
  const ProductSliverGrid({super.key, required this.products});

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: SliverLayoutBuilder(builder: (context, box) {
          const gap = 14.0;
          final width = (box.crossAxisExtent - gap) / 2;
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: ProductTile.heightFor(width),
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, i) => ProductTile(product: products[i]),
              childCount: products.length,
            ),
          );
        }),
      );
}
