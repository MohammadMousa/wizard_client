import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/product.dart';
import '../services/api_client.dart';
import '../router/app_router.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import '../theme/brand.dart';
import '../utils/money.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late Product product = widget.product;
  ProductUnit? unit; // null = the base unit

  @override
  void initState() {
    super.initState();
    // List responses carry no units; the single-product call does.
    if (product.units.isEmpty) {
      context.read<ApiClient>().getProductDetail(product.id).then((p) {
        // Keep the list's price: the details answer carries the price without
        // VAT, while lists carry the price the company shows to customers.
        if (mounted) {
          setState(() => product = p.copyWith(price: widget.product.price));
        }
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final name = localeName(product.name, localeService.locale.languageCode);
    final cfg = context.watch<StoreConfigService>();
    final currency = cfg.storeCurrency;
    final withVat = cfg.vatEnabled && !cfg.pricesExcludeVat;
    final shownPrice = unit == null
        ? product.price
        : (unit!.shownPrice(withVat: withVat) ?? product.price * unit!.factor);
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: CircleAvatar(
                radius: 56,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(name, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              formatMoney(shownPrice, currency),
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
            ),
            if (product.units.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.unitPiece),
                    selected: unit == null,
                    onSelected: (_) => setState(() => unit = null),
                  ),
                  for (final u in product.units)
                    ChoiceChip(
                      label: Text(
                          '${localeName(u.name, localeService.locale.languageCode)}'
                          '${u.shownPrice(withVat: withVat) != null ? ' · ${formatMoney(u.shownPrice(withVat: withVat)!, currency)}' : ''}'),
                      selected: unit?.id == u.id,
                      onSelected: (_) => setState(() => unit = u),
                    ),
                ],
              ),
            ],
            if (!product.active) ...[
              const SizedBox(height: 8),
              Text(l10n.productDetailUnavailable, style: const TextStyle(color: Brand.bad)),
            ],
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(product.soldByWeight
                    ? l10n.soldByWeightNotOnline
                    : l10n.productDetailAddToCart),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18)),
                onPressed: !product.orderableOnline
                    ? null
                    : () {
                        context.read<OrderFlowController>().addProduct(product, unit: unit);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$name — ${l10n.productDetailAddToCart}')),
                        );
                        Navigator.of(context).pushNamed(Routes.cart);
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
