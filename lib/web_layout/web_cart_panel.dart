import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/cart_item.dart';
import '../models/quote.dart';
import '../router/app_router.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../widgets/shop_closed_note.dart';
import '../utils/cart_actions.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import '../widgets/category_art.dart';
import '../widgets/dashed_rule.dart';
import '../widgets/quantity_stepper.dart';

/// The live cart beside the shop (or in the drawer): the lines scroll, and the
/// totals and Checkout stay fixed at the bottom.
class WebCartPanel extends StatefulWidget {
  final bool closable;
  const WebCartPanel({super.key, this.closable = false});

  @override
  State<WebCartPanel> createState() => _WebCartPanelState();
}

class _WebCartPanelState extends State<WebCartPanel> with CartActions {
  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final flow = context.watch<OrderFlowController>();
    final cfg = context.watch<StoreConfigService>();
    final branch =
        localeName(cfg.storeDisplayName, localeService.locale.languageCode);
    final currency = cfg.storeCurrency ?? flow.order?.currency;
    final quote = flow.cart.isEmpty ? null : flow.quote;
    final empty = flow.cart.isEmpty;
    final zeroDue = quote != null && quote.total <= 0;
    final canCheckout = !empty &&
        !flow.busy &&
        !creatingOrder &&
        !zeroDue &&
        context.watch<StoreConfigService>().takingOrders;

    return LayoutBuilder(builder: (context, box) {
      // In a very short window the whole panel scrolls instead.
      final short = box.maxHeight < 460;
      final head = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.yourCart, style: Brand.display(context, size: 22)),
                if (branch.isNotEmpty)
                  Text(l10n.cartFromBranch(branch),
                      style: TextStyle(fontSize: 13, color: c.ink2)),
              ],
            ),
          ),
          if (!empty)
            IconButton(
              tooltip: l10n.clearCartTooltip,
              icon: Icon(Icons.remove_shopping_cart_outlined, color: c.bad),
              onPressed: flow.clearCart,
            ),
          if (widget.closable)
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
      );

      final lines = [
        for (final item in flow.cart)
          _Line(
            key: ValueKey(item.productId),
            item: item,
            line: quote?.items
                .where((l) => l.productId == item.productId)
                .firstOrNull,
          ),
      ];

      final emptyNote = Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 8),
        child: Column(children: [
          Text(l10n.cartEmptyTitle, style: Brand.display(context, size: 18)),
          const SizedBox(height: 6),
          Text(l10n.webCartEmptySubtitle,
              textAlign: TextAlign.center, style: TextStyle(color: c.ink2)),
        ]),
      );

      final summary = empty
          ? const SizedBox.shrink()
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (flow.lastError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child:
                        Text(flow.lastError!, style: TextStyle(color: c.bad)),
                  ),
                const SizedBox(height: 10),
                _totals(context, quote, currency, cfg),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: quote?.coupon == null
                      ? TextButton.icon(
                          icon: const Icon(Icons.local_offer_outlined,
                              size: 18),
                          label: Text(l10n.couponButtonTooltip),
                          onPressed: openCouponSheet,
                        )
                      : TextButton.icon(
                          icon: const Icon(Icons.close, size: 18),
                          label: Text(
                              '${l10n.couponRemove} ${quote!.coupon!.code}'),
                          onPressed: flow.removeCoupon,
                        ),
                ),
                const ShopClosedNote(padding: EdgeInsets.only(bottom: 8)),
                if (zeroDue)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l10n.cartZeroDueHint,
                        style: TextStyle(
                            color: c.bad, fontWeight: FontWeight.w600)),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16))),
                  onPressed: canCheckout
                      ? () =>
                          Navigator.of(context).pushNamed(Routes.checkout)
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.cartCheckoutButton,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(formatMoney(quote?.total ?? 0, currency),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            );

      const padding = EdgeInsets.fromLTRB(24, 22, 24, 20);
      if (short) {
        return ListView(padding: padding, children: [
          head,
          const SizedBox(height: 10),
          if (empty) emptyNote else ...lines,
          summary,
        ]);
      }
      return Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head,
            const SizedBox(height: 10),
            Expanded(
              child: empty
                  ? SingleChildScrollView(primary: false, child: emptyNote)
                  : ListView.separated(
                      primary: false,
                      itemCount: lines.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) => lines[i],
                    ),
            ),
            summary,
          ],
        ),
      );
    });
  }

  Widget _totals(BuildContext context, Quote? quote, String? currency,
      StoreConfigService cfg) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    Widget row(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                  child: Text(label, style: TextStyle(color: color ?? c.ink2))),
              Text(value, style: TextStyle(color: color ?? c.ink2)),
            ],
          ),
        );
    final coupon = quote?.coupon;
    final offers =
        (quote?.discountAmount ?? 0) - (coupon?.discountAmount ?? 0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: c.sheet2, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(l10n.cartSubtotal,
              formatMoney(quote?.itemsTotal ?? 0, currency)),
          if (offers > 0.004)
            row(l10n.cartDiscount, formatMoney(offers, currency, sign: '-'),
                color: c.good),
          if (coupon != null)
            row('${l10n.couponRowLabel} ${coupon.code}',
                formatMoney(coupon.discountAmount, currency, sign: '-'),
                color: c.good),
          if ((quote?.vatEnabled ?? cfg.vatEnabled) && cfg.pricesExcludeVat)
            row(l10n.cartTax, formatMoney(quote?.tax ?? 0, currency)),
          const SizedBox(height: 8),
          const DashedRule(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.cartTotal, style: Brand.display(context, size: 22)),
              Flexible(
                child: Text(formatMoney(quote?.total ?? 0, currency),
                    style: Brand.display(context, size: 22)),
              ),
            ],
          ),
          if ((quote?.vatEnabled ?? cfg.vatEnabled) && !cfg.pricesExcludeVat)
            Text(
                quote == null
                    ? l10n.vatIncluded
                    : '${l10n.vatIncluded} ${formatMoney(quote.tax, currency)}',
                style: TextStyle(fontSize: 12, color: c.ink3)),
        ],
      ),
    );
  }
}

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
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 52,
              height: 52,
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
                        size: 14, weight: FontWeight.w600, height: 1.25)),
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
                const SizedBox(height: 6),
                QuantityStepper(
                  qty: item.quantity,
                  height: 38,
                  onAdd: () => flow.updateQuantity(
                      item.productId, item.quantity + 1),
                  onRemove: () => flow.updateQuantity(
                      item.productId, item.quantity - 1),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
              l == null
                  ? '—'
                  : formatMoney(l.lineTotal - discount, currency),
              style: Brand.display(context, size: 15)),
        ],
      ),
    );
  }
}
