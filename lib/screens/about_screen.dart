import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../services/app_info.dart';
import '../state/store_config_service.dart';
import '../utils/shop_info.dart';
import '../utils/store_rating.dart';
import '../widgets/page_column.dart';
import '../widgets/settings_group.dart';

/// The shop this app belongs to, and the app's version.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final shop = context.watch<StoreConfigService>();
    final lang = Localizations.localeOf(context).languageCode;
    final brand = shop.shopName(lang);
    final name = brand.isEmpty ? 'Wizard' : brand;
    final logo = shop.brandLogoUrl;
    final mark = Icon(Icons.storefront_outlined, size: 56, color: scheme.primary);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutTitle)),
      body: SafeArea(
        child: PageColumn(
          maxWidth: 520,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: logo == null
                    ? mark
                    : Image.network(logo,
                        width: 112,
                        height: 112,
                        errorBuilder: (_, __, ___) => mark),
              ),
              const SizedBox(height: 12),
              Text(name,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 20),
              SettingsGroup(children: [
                SettingsRow(
                    icon: Icons.description_outlined,
                    label: l10n.aboutTerms,
                    onTap: () =>
                        openShopPage(context, ShopPage.terms, l10n.aboutTerms)),
                SettingsRow(
                    icon: Icons.privacy_tip_outlined,
                    label: l10n.aboutPrivacy,
                    onTap: () => openShopPage(
                        context, ShopPage.privacy, l10n.aboutPrivacy)),
                if (canRateApp)
                  SettingsRow(
                      icon: Icons.star_outline,
                      label: l10n.rateApp,
                      onTap: () => rateApp(context)),
                SettingsRow(
                    icon: Icons.mail_outline,
                    label: l10n.aboutContact,
                    onTap: () => showSupportContact(context)),
              ]),
              const SizedBox(height: 20),
              Text('Wizard ${AppInfo.version} (${AppInfo.buildNumber})',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: scheme.outline)),
            ],
          ),
        ),
      ),
    );
  }
}
