import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/cart_item.dart';
import '../models/quote.dart';
import '../widgets/shop_closed_note.dart';
import '../utils/layout.dart';
import '../web_layout/web_shop.dart';
import '../router/app_router.dart';
import '../state/browsing_mode_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import '../utils/scan_actions.dart';
import '../widgets/category_art.dart';
import '../widgets/head_sheet.dart';
import '../widgets/quantity_stepper.dart';
import '../widgets/wizard_bottom_nav.dart';
import '../utils/cart_actions.dart';

/// The cart: the lines scroll, and the summary panel stays fixed at the bottom.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> with CartActions {
  @override
  Widget build(BuildContext context) {
    // On a wide screen the cart lives beside the shop, or in its drawer.
    if (isWebLayout(context)) return const WebShop(openCart: true);
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final flow = context.watch<OrderFlowController>();
    final cfg = context.watch<StoreConfigService>();
    final isShopping =
        context.watch<BrowsingModeService>().mode == BrowsingMode.shopping;
    final quote = flow.quote;
    final currency = cfg.storeCurrency ?? flow.order?.currency;
    final empty = flow.cart.isEmpty;
    final branch =
        localeName(cfg.storeDisplayName, localeService.locale.languageCode);

    return Scaffold(
      bottomNavigationBar: const WizardBottomNav(current: BottomNavTab.cart),
      body: HeadSheet(
        header: PageHeader(
            title: l10n.yourCart,
            subtitle: branch.isEmpty ? null : l10n.cartFromBranch(branch)),
        body: Column(
          children: [
            if (flow.lastError != null)
              Container(
                width: double.infinity,
                color: c.badBg,
                padding: const EdgeInsets.all(12),
                child: Text(flow.lastError!, style: TextStyle(color: c.bad)),
              ),
            Expanded(
              child: empty
                  ? _EmptyCart(isShopping: isShopping)
                  : ListView.separated(
                      padding: const EdgeInsets.only(top: 8, bottom: 8),
                      itemCount: flow.cart.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final item = flow.cart[i];
                        return _Line(
                          key: ValueKey(item.productId),
                          item: item,
                          line: quote?.items
                              .where((l) => l.productId == item.productId)
                              .firstOrNull,
                        );
                      },
                    ),
            ),
            _CartSummaryCard(
              subtotal: empty ? 0 : quote?.itemsTotal ?? 0.0,
              tax: (quote?.vatEnabled ?? cfg.vatEnabled)
                  ? (empty ? 0 : quote?.tax ?? 0.0)
                  : null,
              total: empty ? 0 : quote?.total ?? 0.0,
              discount: empty ? 0 : quote?.discountAmount ?? 0.0,
              coupon: empty ? null : quote?.coupon,
              vatIncluded: cfg.vatEnabled && !cfg.pricesExcludeVat,
              currency: currency,
              l10n: l10n,
              // A cart the offers bring down to nothing due is not an order.
              zeroDue: quote != null && !empty && quote.total <= 0,
              canCheckout: !empty &&
                  cfg.takingOrders &&
                  !flow.busy &&
                  !creatingOrder &&
                  !(quote != null && quote.total <= 0),
              onCoupon: empty ? null : openCouponSheet,
              onRemoveCoupon: () => flow.removeCoupon(),
              onClear: empty
                  ? null
                  : () {
                      flow.clearCart();
                      goHomeKeepingLanding(Navigator.of(context));
                    },
              checkoutLabel:
                  isShopping ? l10n.checkoutButton : l10n.cartCheckoutButton,
              onCheckout: isShopping
                  ? payInCart
                  : () => Navigator.of(context).pushNamed(Routes.checkout),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  final bool isShopping;
  const _EmptyCart({required this.isShopping});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.cartEmptyTitle, style: Brand.display(context, size: 19)),
          const SizedBox(height: 6),
          Text(l10n.cartEmptySubtitle,
              textAlign: TextAlign.center, style: TextStyle(color: c.ink2)),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => isShopping
                ? openCameraAndAddToCart(context)
                : openSection(context, BottomNavTab.browse),
            child: Text(
                isShopping ? l10n.ctaStartScanning : l10n.browseProducts),
          ),
        ]),
      ),
    );
  }
}

/// One line: picture, name, stepper and the server's line total.
class _Line extends StatelessWidget {
  final CartItem item;
  final QuoteLine? line;
  const _Line({super.key, required this.item, required this.line});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final flow = context.read<OrderFlowController>();
    final l = line;
    final currency = context.watch<StoreConfigService>().storeCurrency;
    final discount = l?.discountAmount ?? 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 56,
              height: 56,
              child: ProductThumb(
                  imageResourceId: item.imageResourceId,
                  categoryId: item.categoryId,
                  glyphScale: 0.48),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(localeName(item.name, localeService.locale.languageCode),
                    style: Brand.display(context,
                        size: 15, weight: FontWeight.w600, height: 1.25)),
                if (item.unitName != null)
                  Text(localeName(item.unitName!, localeService.locale.languageCode),
                      style: TextStyle(fontSize: 12, color: c.ink3)),
                if (discount > 0)
                  Text(
                      offerLabel(l?.offer,
                          localeService.locale.languageCode, l10n.cartOffer),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.good)),
                const SizedBox(height: 8),
                QuantityStepper(
                  qty: item.quantity,
                  height: 40,
                  onAdd: () => flow.updateQuantity(
                      item.productId, item.quantity + 1),
                  onRemove: () => flow.updateQuantity(
                      item.productId, item.quantity - 1),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (l != null && discount > 0)
                Text(formatMoney(l.lineTotal, currency),
                    style: TextStyle(
                        fontSize: 12,
                        color: c.ink3,
                        decoration: TextDecoration.lineThrough)),
              Text(
                  l == null
                      ? '—'
                      : formatMoney(l.lineTotal - discount, currency),
                  style: Brand.display(context, size: 16)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Summary card — collapsed shows only the grand total; subtotal/tax only
// show once expanded. Always rendered (even on an empty cart, as 0.00) so
// the layout never jumps between empty and non-empty states. ──────────────

class _CartSummaryCard extends StatefulWidget {
  final double subtotal;
  final double discount;
  final AppliedCoupon? coupon;
  final double? tax;
  final bool vatIncluded;
  final double total;
  final String? currency;
  final AppLocalizations l10n;
  final bool canCheckout;
  final bool zeroDue;
  final VoidCallback? onCoupon;
  final VoidCallback onRemoveCoupon;
  final VoidCallback? onClear;
  final VoidCallback onCheckout;
  final String checkoutLabel;

  const _CartSummaryCard({
    required this.subtotal,
    required this.discount,
    required this.coupon,
    required this.tax,
    required this.vatIncluded,
    required this.total,
    required this.currency,
    required this.l10n,
    required this.canCheckout,
    required this.zeroDue,
    required this.onCoupon,
    required this.onRemoveCoupon,
    required this.onClear,
    required this.onCheckout,
    required this.checkoutLabel,
  });

  @override
  State<_CartSummaryCard> createState() => _CartSummaryCardState();
}

class _CartSummaryCardState extends State<_CartSummaryCard> {
  bool _expanded = false;

  // Wide/landscape screens: the card stops growing past this and centers
  // instead, so the header and buttons don't stretch edge-to-edge forever.
  static const _maxWidth = 480.0;

  Widget _circleButton({
    required Color color,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: onPressed == null ? color.withValues(alpha: 0.4) : color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icon, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = widget.l10n;
    final coupon = widget.coupon;
    // The coupon's share is already inside the total discount; show the
    // offers' part and the coupon's part as separate rows.
    final offersDiscount =
        coupon == null ? widget.discount : widget.discount - coupon.discountAmount;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Card(
            elevation: 0,
            color: WizardColors.of(context).sheet2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Text(
                          l10n.cartTotal,
                          style: TextStyle(color: scheme.outline, fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        Text(
                          _fmt(widget.total, widget.currency),
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          _expanded ? Icons.expand_less : Icons.expand_more,
                          color: scheme.outline,
                        ),
                      ],
                    ),
                  ),
                ),
                if (coupon != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                    child: Row(
                      children: [
                        Icon(Icons.local_offer_outlined,
                            size: 20, color: Brand.good),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${l10n.couponRowLabel} ${coupon.code}',
                            style: TextStyle(
                                color: Brand.good,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            _fmt(coupon.discountAmount, widget.currency, sign: '-'),
                            style: TextStyle(
                                color: Brand.good,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: l10n.couponRemove,
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: widget.onRemoveCoupon,
                        ),
                      ],
                    ),
                  ),
                if (widget.vatIncluded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(l10n.vatIncluded,
                          style: TextStyle(fontSize: 12, color: scheme.outline)),
                    ),
                  ),
                if (_expanded) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      children: [
                        _SummaryRow(l10n.cartSubtotal, widget.subtotal, currency: widget.currency),
                        const SizedBox(height: 4),
                        if (offersDiscount > 0) ...[
                          _SummaryRow(
                            l10n.cartDiscount,
                            -offersDiscount,
                            currency: widget.currency,
                          ),
                          const SizedBox(height: 4),
                        ],
                        if (coupon != null) ...[
                          _SummaryRow(
                            '${l10n.couponRowLabel} (${coupon.code})',
                            -coupon.discountAmount,
                            currency: widget.currency,
                          ),
                          const SizedBox(height: 4),
                        ],
                        if (widget.tax != null)
                          _SummaryRow(
                              widget.vatIncluded ? l10n.vatIncluded : l10n.cartTax,
                              widget.tax!,
                              currency: widget.currency),
                      ],
                    ),
                  ),
                ],
                const ShopClosedNote(padding: EdgeInsets.only(bottom: 8)),
                if (widget.zeroDue)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Text(
                      l10n.cartZeroDueHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: scheme.error, fontWeight: FontWeight.w600),
                    ),
                  ),
                // Action row: round coupon button, wide pay button, round
                // clear button. The row follows the language direction, so
                // in Arabic the coupon button sits on the right and clear on
                // the left, and in English they swap.
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Row(
                    children: [
                      _circleButton(
                        color: Theme.of(context).colorScheme.primary,
                        icon: Icons.local_offer_outlined,
                        tooltip: l10n.couponButtonTooltip,
                        onPressed: widget.onCoupon,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: widget.canCheckout ? widget.onCheckout : null,
                            child: Text(
                              widget.checkoutLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _circleButton(
                        color: Brand.bad,
                        icon: Icons.remove_shopping_cart_outlined,
                        tooltip: l10n.clearCartTooltip,
                        onPressed: widget.onClear,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final double value;
  final String? currency;
  const _SummaryRow(this.label, this.value, {this.currency});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        Text(_fmt(value, currency), style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

String _fmt(double amount, String? currency, {String sign = ''}) =>
    formatMoney(amount, currency, sign: sign);
