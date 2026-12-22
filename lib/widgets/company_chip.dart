import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/marketplace_company.dart';
import '../router/app_router.dart';
import '../screens/marketplace_home_screen.dart';
import '../services/api_client.dart';
import '../state/marketplace_service.dart';
import '../state/order_flow_controller.dart';
import '../theme/brand.dart';
import '../utils/locale_name.dart';

/// Marketplace build: the open shop's name and logo in the header; tapping
/// it lets the customer switch to another company. Shows nothing in a
/// company build.
class CompanyChip extends StatelessWidget {
  /// Logo only, for a narrow header.
  final bool compact;
  const CompanyChip({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.isMarketplace) return const SizedBox.shrink();
    final service = context.watch<MarketplaceService>();
    final company = service.current;
    if (company == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final name = localeName(company.name, lang);

    return Tooltip(
      message: l10n.marketplaceSwitchShop,
      child: Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => switchCompany(context),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 5, 10, 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CompanyLogo(company: company, size: 26),
              if (!compact) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Brand.display(context,
                          size: 14,
                          weight: FontWeight.w600,
                          color: Colors.white)),
                ),
              ],
              const Icon(Icons.keyboard_arrow_down,
                  size: 18, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Lists the companies; picking another one asks first when the cart has
/// items (one company per cart), then opens its shop.
Future<void> switchCompany(BuildContext context) async {
  final service = context.read<MarketplaceService>();
  final flow = context.read<OrderFlowController>();
  final api = context.read<ApiClient>();
  final nav = Navigator.of(context);
  final l10n = AppLocalizations.of(context)!;
  final lang = Localizations.localeOf(context).languageCode;

  final picked = await showModalBottomSheet<MarketplaceCompany>(
    context: context,
    builder: (sheet) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Text(l10n.marketplaceChoose,
              style: Brand.display(sheet, size: 20)),
        ),
        for (final company in service.companies)
          ListTile(
            leading: CompanyLogo(company: company, size: 40),
            title: Text(localeName(company.name, lang)),
            trailing: company.code == AppConfig.companyCode
                ? const Icon(Icons.check)
                : null,
            onTap: () => Navigator.of(sheet).pop(company),
          ),
      ]),
    ),
  );
  if (picked == null || picked.code == AppConfig.companyCode) return;
  if (flow.cart.isNotEmpty) {
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l10n.marketplaceSwitchTitle),
        content: Text(l10n.marketplaceSwitchBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: Text(l10n.commonCancel)),
          FilledButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: Text(l10n.marketplaceSwitchConfirm)),
        ],
      ),
    );
    if (ok != true) return;
  }
  await service.select(api, flow, picked);
  goHomeKeepingLanding(nav);
}
