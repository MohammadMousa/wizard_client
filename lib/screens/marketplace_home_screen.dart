import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/marketplace_company.dart';
import '../services/api_client.dart';
import '../state/locale_service.dart';
import '../state/marketplace_service.dart';
import '../state/order_flow_controller.dart';
import '../theme/brand.dart';
import '../utils/locale_name.dart';

/// Marketplace build: the first screen. Wizard's own look, with a card for
/// each company that is listed; tapping one opens its shop.
class MarketplaceHomeScreen extends StatefulWidget {
  const MarketplaceHomeScreen({super.key});

  @override
  State<MarketplaceHomeScreen> createState() => _MarketplaceHomeScreenState();
}

class _MarketplaceHomeScreenState extends State<MarketplaceHomeScreen> {
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    final service = context.read<MarketplaceService>();
    if (service.companies.isEmpty && !service.loading) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => service.load(context.read<ApiClient>()));
    }
  }

  Future<void> _open(MarketplaceCompany company) async {
    setState(() => _opening = true);
    try {
      await context.read<MarketplaceService>().select(context.read<ApiClient>(),
          context.read<OrderFlowController>(), company);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = WizardColors.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final service = context.watch<MarketplaceService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          TextButton(
            onPressed: () => localeService.setLocale(
                lang == 'ar' ? const Locale('en') : const Locale('ar')),
            child: Text(lang == 'ar' ? 'EN' : 'عربي',
                style: TextStyle(color: c.headMuted)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(children: [
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.marketplaceChoose,
                      textAlign: TextAlign.center,
                      style: Brand.display(context, size: 28)),
                  const SizedBox(height: 8),
                  Text(l10n.marketplaceChooseHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.ink2)),
                  const SizedBox(height: 28),
                  if (service.loading && service.companies.isEmpty)
                    const CircularProgressIndicator()
                  else if (service.companies.isEmpty)
                    Column(children: [
                      Text(l10n.marketplaceEmpty,
                          style: TextStyle(color: c.ink2)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                          onPressed: () =>
                              service.load(context.read<ApiClient>()),
                          child: Text(l10n.browseRetry)),
                    ])
                  else
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final company in service.companies)
                          _CompanyCard(
                            company: company,
                            lang: lang,
                            onTap: _opening ? null : () => _open(company),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (_opening)
          const Positioned.fill(
              child: ColoredBox(
                  color: Color(0x33000000),
                  child: Center(child: CircularProgressIndicator()))),
      ]),
    );
  }
}

class _CompanyCard extends StatelessWidget {
  final MarketplaceCompany company;
  final String lang;
  final VoidCallback? onTap;
  const _CompanyCard(
      {required this.company, required this.lang, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    return SizedBox(
      width: 220,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        elevation: 1,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CompanyLogo(company: company, size: 72),
              const SizedBox(height: 14),
              Text(localeName(company.name, lang),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Brand.display(context, size: 17, color: c.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A company's logo, or its first letter when it has none or cannot load.
class CompanyLogo extends StatelessWidget {
  final MarketplaceCompany company;
  final double size;
  const CompanyLogo({super.key, required this.company, required this.size});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final name = localeName(company.name, lang);
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: c.saffron.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(size / 4)),
      child: Text(name.isEmpty ? '?' : name.characters.first,
          style: TextStyle(
              fontSize: size / 2, fontWeight: FontWeight.w700, color: c.ink)),
    );
    final logo = company.logoUrl;
    if (logo == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 4),
      child: Image.network(logo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback),
    );
  }
}
