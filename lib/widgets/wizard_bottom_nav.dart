import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/browsing_mode_service.dart';
import '../state/order_flow_controller.dart';
import '../theme/brand.dart';
import '../utils/layout.dart';

enum BottomNavTab { home, browse, cart, orders }

/// Opens a main section. Home stays underneath the others.
void openSection(BuildContext context, BottomNavTab tab) {
  final nav = Navigator.of(context);
  final width = MediaQuery.sizeOf(context).width;
  // With the cart beside the shop, "view cart" means going to the shop.
  if (tab == BottomNavTab.home ||
      (tab == BottomNavTab.cart && width >= cartColumnFrom)) {
    nav.popUntil((r) => r.isFirst);
    return;
  }
  nav.pushNamedAndRemoveUntil(
      switch (tab) {
        BottomNavTab.browse => Routes.browse,
        BottomNavTab.cart => Routes.cart,
        _ => Routes.orders,
      },
      (r) => r.isFirst);
}

/// The four tabs: Home, Browse, Cart, Orders.
class WizardBottomNav extends StatelessWidget {
  final BottomNavTab current;
  const WizardBottomNav({super.key, required this.current});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final restricted =
        context.watch<BrowsingModeService>().mode == BrowsingMode.shopping;
    final count = context
        .watch<OrderFlowController>()
        .cart
        .fold<int>(0, (sum, x) => sum + x.quantity);

    final items = [
      (BottomNavTab.home, Icons.home_outlined, l10n.navHome),
      if (!restricted)
        (BottomNavTab.browse, Icons.grid_view_outlined, l10n.navBrowse),
      (BottomNavTab.cart, Icons.shopping_bag_outlined, l10n.navCart),
      if (!restricted)
        (BottomNavTab.orders, Icons.receipt_long_outlined, l10n.navOrders),
    ];

    return Material(
      color: c.sheet,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: c.rule))),
          child: Row(
            children: [
              for (final (tab, icon, label) in items)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: tab == current
                        ? null
                        : () => openSection(context, tab),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // The saffron mark over the selected tab.
                        Container(
                          width: 28,
                          height: 3,
                          decoration: BoxDecoration(
                              color: tab == current
                                  ? c.saffron
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(height: 9),
                        Badge(
                          isLabelVisible: tab == BottomNavTab.cart && count > 0,
                          backgroundColor: c.saffron,
                          textColor: const Color(0xFF2A1646),
                          label: Text('$count'),
                          child: Icon(icon,
                              color: tab == current ? c.plum : c.ink3),
                        ),
                        const SizedBox(height: 3),
                        Text(label,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tab == current ? c.plum : c.ink3)),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
