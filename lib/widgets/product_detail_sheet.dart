import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/product.dart';
import '../services/api_client.dart';
import '../state/catalog_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import 'category_art.dart';
import 'price_text.dart';
import 'quantity_stepper.dart';
import 'wizard_bottom_nav.dart';

/// The product's details: a sheet from the bottom on a phone, a centered
/// dialog on a wide screen.
Future<void> showProductSheet(BuildContext context, Product product) =>
    isWebLayout(context)
        ? showDialog(
            context: context,
            builder: (_) => Dialog(
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(20),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ProductDetailSheet(product: product, dialog: true),
              ),
            ),
          )
        : showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => ProductDetailSheet(product: product),
          );

/// The product, from the bottom: picture, category, name, price, description
/// and one action row.
class ProductDetailSheet extends StatefulWidget {
  final Product product;

  /// Shown in a dialog: picture beside the details when there is room.
  final bool dialog;
  const ProductDetailSheet(
      {super.key, required this.product, this.dialog = false});

  @override
  State<ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<ProductDetailSheet> {
  late Product _product = widget.product;
  ProductUnit? _unit; // null = the base unit

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    try {
      final full = await context.read<ApiClient>().getProductDetail(_product.id);
      // Keep the list's price: the details answer carries the price without
      // VAT, while lists carry the price the company shows to customers.
      if (mounted) {
        setState(() {
          _product = full.copyWith(price: widget.product.price);
          // Open on the unit already in the cart for this product.
          final inCart =
              context.read<OrderFlowController>().cart.where((x) => x.productId == _product.id).firstOrNull;
          _unit = _product.units.where((u) => u.id == inCart?.unitId).firstOrNull;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final flow = context.watch<OrderFlowController>();
    final cfg = context.watch<StoreConfigService>();
    final currency = cfg.storeCurrency;
    final qty = flow.cart
        .where((x) => x.productId == _product.id && x.unitId == _unit?.id)
        .fold<int>(0, (s, x) => s + x.quantity);
    final unitPrice = _unit == null
        ? null
        : (cfg.vatEnabled && !cfg.pricesExcludeVat
            ? _unit!.priceWithVat
            : _unit!.priceExVat);
    final shownPrice = _unit == null
        ? _product.price
        : (unitPrice ?? _product.price * _unit!.factor);
    final categoryId = _product.categoryId ?? widget.product.categoryId;
    final category = context
        .watch<CatalogService>()
        .categories
        .where((x) => x.id == categoryId)
        .firstOrNull;
    final description = localeName(_product.description, lang);
    final vatNote = cfg.vatEnabled && !cfg.pricesExcludeVat
        ? l10n.vatIncluded
        : null;

    final buttonStyle = FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)));
    // Set on the label: a button textStyle would drop the app's font.
    const label = TextStyle(fontWeight: FontWeight.w600, fontSize: 16);

    final Widget actions;
    if (!_product.orderableOnline) {
      actions = FilledButton(
          style: buttonStyle,
          onPressed: null,
          child: Text(
              _product.soldByWeight
                  ? l10n.soldByWeightNotOnline
                  : l10n.productDetailUnavailable,
              style: label));
    } else if (qty == 0) {
      actions = FilledButton(
          style: buttonStyle,
          onPressed: () => flow.addProduct(_product, unit: _unit),
          child: Text(
              '${l10n.productDetailAddToCart}, ${formatMoney(shownPrice, currency)}',
              style: label));
    } else {
      actions = Row(children: [
        SizedBox(
          width: 140,
          child: QuantityStepper(
            qty: qty,
            height: 54,
            fullWidth: true,
            onAdd: () => flow.addProduct(_product, unit: _unit),
            onRemove: () => flow.updateQuantity(_product.id, qty - 1),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
            style: buttonStyle,
            onPressed: () {
              // The sheet's own context goes away with it.
              final navigator = Navigator.of(context);
              navigator.pop();
              // On a wide screen the cart is already there: keep shopping.
              if (!widget.dialog) {
                openSection(navigator.context, BottomNavTab.cart);
              }
            },
            child: Text(widget.dialog ? l10n.keepShopping : l10n.viewCart,
                style: label),
          ),
        ),
      ]);
    }

    final details = <Widget>[
                    if (category != null)
                      Text(localeName(category.name, lang),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.ink2)),
                    const SizedBox(height: 4),
                    Text(localeName(_product.name, lang),
                        style: Brand.display(context, size: 24, height: 1.15)),
                    const SizedBox(height: 6),
                    PriceText(shownPrice, currency,
                        size: 24, note: vatNote),
                    if (_product.units.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        ChoiceChip(
                          label: Text(l10n.unitPiece),
                          selected: _unit == null,
                          onSelected: (_) => setState(() => _unit = null),
                        ),
                        for (final u in _product.units)
                          ChoiceChip(
                            label: Text(localeName(u.name, lang)),
                            selected: _unit?.id == u.id,
                            onSelected: (_) => setState(() => _unit = u),
                          ),
                      ]),
                    ],
                    if (description.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(description,
                          style: TextStyle(color: c.ink2, height: 1.5)),
                    ],
    ];

    Widget picture(double scale) => ProductThumb(
        imageResourceId: _product.imageResourceId,
        categoryId: categoryId,
        glyphScale: scale);

    if (widget.dialog) {
      final wide = MediaQuery.sizeOf(context).width >= railFrom;
      final text = Padding(
        padding: const EdgeInsets.fromLTRB(30, 30, 30, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [...details, const SizedBox(height: 24), actions],
        ),
      );
      return Material(
        color: c.sheet,
        child: Stack(children: [
          SingleChildScrollView(
            child: wide
                ? IntrinsicHeightRow(
                    picture: picture(0.34), text: text)
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    AspectRatio(aspectRatio: 16 / 9, child: picture(0.3)),
                    text,
                  ]),
          ),
          PositionedDirectional(
            top: 14,
            end: 14,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                  backgroundColor: c.sheet, foregroundColor: c.ink),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ]),
      );
    }

    return Material(
      color: c.sheet,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(28), topEnd: Radius.circular(12)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(aspectRatio: 16 / 10, child: picture(0.3)),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    20, 18, 20, 22 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...details, const SizedBox(height: 18), actions],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The dialog's two columns: a fixed-height picture beside the text.
class IntrinsicHeightRow extends StatelessWidget {
  final Widget picture;
  final Widget text;
  const IntrinsicHeightRow(
      {super.key, required this.picture, required this.text});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 21, child: SizedBox(height: 380, child: picture)),
          Expanded(
            flex: 20,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 380),
              child: text,
            ),
          ),
        ],
      );
}
