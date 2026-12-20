import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';

/// Says the shop takes no orders for now; nothing while it does.
class ShopClosedNote extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  const ShopClosedNote({super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    if (context.watch<StoreConfigService>().takingOrders) {
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Brand.warnBg : Brand.warn;
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: dark ? Brand.warn : Brand.warnBg,
            borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.pause_circle_outline, color: ink, size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(AppLocalizations.of(context)!.storeNotTakingOrders,
                style: TextStyle(color: ink, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}
