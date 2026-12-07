import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import '../theme/brand.dart';
import '../utils/money.dart';
import '../utils/bidi.dart';

class SuccessScreen extends StatelessWidget {
  const SuccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final flow = context.watch<OrderFlowController>();
    final order = flow.order;
    final l10n = AppLocalizations.of(context)!;
    final excludeVat = context.watch<StoreConfigService>().pricesExcludeVat;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.receiptTitle), automaticallyImplyLeading: false),
      body: order == null
          ? const Center(child: Text('No order to show'))
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.check_circle, color: Brand.good, size: 64),
                  const SizedBox(height: 16),
                  Text(l10n.successPaid, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 24),
                  Expanded(
                    child: ListView(
                      children: [
                        ...order.items.map(
                          (line) => ListTile(
                            title: Text(localeName(
                                line.name, localeService.locale.languageCode)),
                            subtitle: Text('x${line.quantity}'),
                            // Before discount: the discount rows below take it
                            // off, so the rows add up to the total.
                            trailing: Text(
                                formatMoney(line.lineTotal, order.currency)),
                          ),
                        ),
                        const Divider(),
                        if (order.discountAmount -
                                (order.coupon?.discountAmount ?? 0) >
                            0)
                          ListTile(
                            title: Text(l10n.cartDiscount),
                            trailing: Text(formatMoney(
                                order.discountAmount -
                                    (order.coupon?.discountAmount ?? 0),
                                order.currency,
                                sign: '-')),
                          ),
                        if (order.coupon != null)
                          ListTile(
                            title: Text(
                                '${l10n.couponRowLabel} (${order.coupon!.code})'),
                            trailing: Text(formatMoney(
                                order.coupon!.discountAmount, order.currency,
                                sign: '-')),
                          ),
                        if (order.shippingMethod != null)
                          ListTile(
                            title: Text(order.shippingMethod == 'PICKUP'
                                ? '${l10n.shipLabel} · ${l10n.shipPickup}'
                                : '${l10n.shipLabel} · ${l10n.shipFree}'),
                            subtitle: order.shippingAddress == null
                                ? null
                                : Text(isolate(order.shippingAddress!.summary)),
                            trailing: Text(order.shippingAmount > 0
                                ? formatMoney(
                                    order.shippingAmount, order.currency)
                                : l10n.shipFreeAmount),
                          ),
                        if (order.vatEnabled && excludeVat)
                          ListTile(
                            title: Text(l10n.cartTax),
                            trailing:
                                Text(formatMoney(order.tax, order.currency)),
                          ),
                        ListTile(
                          title: Text(l10n.cartTotal),
                          trailing: Text(
                            formatMoney(order.total, order.currency),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        // Prices include VAT: it is already inside the total.
                        if (order.vatEnabled && !excludeVat)
                          ListTile(
                            dense: true,
                            title: Text(l10n.vatIncluded),
                            trailing:
                                Text(formatMoney(order.tax, order.currency)),
                          ),
                        // Real now — GET /api/invoices/{orderId} exists and
                        // every order response carries its own invoiceUrl
                        // pre-built. Encode that directly, per the backend
                        // doc, rather than constructing the URL ourselves.
                        if (order.invoiceUrl != null) ...[
                          const Divider(),
                          const SizedBox(height: 12),
                          Text(
                            l10n.successInvoiceQrLabel,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 12),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Theme.of(context).colorScheme.outlineVariant),
                              ),
                              child: QrImageView(
                                data: order.invoiceUrl!,
                                size: 180,
                                backgroundColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: SelectableText(
                              order.invoiceUrl!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: Theme.of(context).colorScheme.outline),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () {
                      context.read<OrderFlowController>().reset();
                      goHomeKeepingLanding(Navigator.of(context));
                    },
                    child: Text(l10n.successNewOrder),
                  ),
                ],
              ),
            ),
    );
  }
}
