import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/money.dart';
import 'wizard_bottom_nav.dart';

/// The saffron bar floating over Home and Browse once the cart has something.
class FloatingCartBar extends StatelessWidget {
  const FloatingCartBar({super.key});

  static const _ink = Color(0xFF2A1646);

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final flow = context.watch<OrderFlowController>();
    final count = flow.cart.fold<int>(0, (s, x) => s + x.quantity);
    if (count == 0) return const SizedBox.shrink();
    final total = flow.quote?.total;
    final currency = context.watch<StoreConfigService>().storeCurrency;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Material(
        color: c.saffron,
        elevation: 8,
        shadowColor: Colors.black45,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openSection(context, BottomNavTab.cart),
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(children: [
              Container(
                constraints: const BoxConstraints(minWidth: 26),
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                    color: _ink, borderRadius: BorderRadius.circular(99)),
                child: Center(
                  widthFactor: 1,
                  child: Text('$count',
                      style: Brand.display(context,
                          size: 14, color: Colors.white)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${l10n.cartItems(count)}, ${l10n.viewCart}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: _ink)),
              ),
              if (total != null)
                Text(formatMoney(total, currency),
                    style: Brand.display(context, size: 18, color: _ink)),
            ]),
          ),
        ),
      ),
    );
  }
}
