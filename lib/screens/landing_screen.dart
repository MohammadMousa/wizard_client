import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/browsing_mode_service.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import '../utils/scan_actions.dart';
import '../config/app_config.dart';
import '../state/marketplace_service.dart';
import 'home_screen.dart';
import 'marketplace_home_screen.dart';
import '../widgets/wizard_app_bar.dart';
import '../widgets/wizard_bottom_nav.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Marketplace build: the customer picks a company before any shop opens.
    if (AppConfig.isMarketplace &&
        !context.watch<MarketplaceService>().hasCompany) {
      return const MarketplaceHomeScreen();
    }
    return switch (context.watch<BrowsingModeService>().mode) {
      BrowsingMode.normal => const HomeScreen(),
      BrowsingMode.shopping => const _ScanLanding(),
    };
  }
}

// ── Normal mode: home page ────────────────────────────────────────────────────

// ── Kiosk / Shopping mode: scan-first landing ─────────────────────────────────

class _ScanLanding extends StatefulWidget {
  const _ScanLanding();

  @override
  State<_ScanLanding> createState() => _ScanLandingState();
}

class _ScanLandingState extends State<_ScanLanding> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mode = context.watch<BrowsingModeService>().mode;
    final isShopping = mode == BrowsingMode.shopping;
    final l10n = AppLocalizations.of(context)!;

    final storeConfig = context.watch<StoreConfigService>();
    final lang = Localizations.localeOf(context).languageCode;
    final appTitle = _resolveAppTitle(storeConfig, lang, l10n);

    return Scaffold(
      appBar: WizardAppBar(title: appTitle),
      bottomNavigationBar: const WizardBottomNav(current: BottomNavTab.home),
      body: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.primaryContainer,
                      boxShadow: [
                        BoxShadow(
                          color: scheme.primary.withOpacity(0.2),
                          blurRadius: 32,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(Icons.qr_code_scanner,
                        size: 68, color: scheme.primary),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    l10n.landingHeadline,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.landingSubtitle,
                    style: TextStyle(color: scheme.outline),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () {
                        if (isShopping) {
                          openCameraAndAddToCart(context);
                        } else {
                          Navigator.of(context).pushNamed(Routes.cart);
                        }
                      },
                      child: Text(
                        isShopping ? l10n.ctaStartScanning : l10n.navShop,
                        style: const TextStyle(fontSize: 17),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Store name (bilingual) once configured, then app_name system property, then l10n default.
String _resolveAppTitle(StoreConfigService cfg, String lang, AppLocalizations l10n) {
  if (cfg.storeId != null) {
    if (cfg.storeDisplayName != null) {
      final name = localeName(cfg.storeDisplayName!, lang);
      if (name.isNotEmpty) return name;
    }
    if (cfg.storeName != null && cfg.storeName!.isNotEmpty) return cfg.storeName!;
  }
  if (cfg.appName != null) {
    final name = localeName(cfg.appName!, lang);
    if (name.isNotEmpty) return name;
  }
  return l10n.appTitle;
}
