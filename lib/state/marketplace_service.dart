import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/marketplace_company.dart';
import '../services/api_client.dart';
import '../services/local_prefs.dart';
import 'auth_service.dart';
import 'catalog_service.dart';
import 'order_flow_controller.dart';
import 'store_config_service.dart';

/// Marketplace build: the companies on offer and the one the customer is
/// shopping at. Only used when [AppConfig.isMarketplace] is true.
class MarketplaceService extends ChangeNotifier {
  List<MarketplaceCompany> companies = const [];
  bool loading = false;
  bool failed = false;

  /// The company whose shop is open, or null while the customer has not
  /// picked one.
  MarketplaceCompany? get current {
    final code = AppConfig.companyCode;
    if (code.isEmpty) return null;
    return companies.where((c) => c.code == code).firstOrNull;
  }

  bool get hasCompany => AppConfig.companyCode.isNotEmpty;

  /// Puts back the company picked last time. Call before the first request.
  void restore() {
    final saved = LocalPrefs.marketplaceCompany;
    if (saved != null && saved.isNotEmpty) AppConfig.setCompanyCode(saved);
  }

  Future<void> load(ApiClient api) async {
    loading = true;
    failed = false;
    notifyListeners();
    try {
      companies = await api.marketplaceCompanies();
      failed = companies.isEmpty;
    } catch (_) {
      failed = true;
    }
    loading = false;
    notifyListeners();
  }

  /// Opens [company]'s shop. Accounts and branches belong to one company, so
  /// the old session, branch and cart are dropped first. The caller asks the
  /// customer before this when the cart has items.
  Future<void> select(ApiClient api, OrderFlowController flow,
      MarketplaceCompany company) async {
    if (AppConfig.companyCode == company.code) return;
    flow.reset();
    await authService.logout(api);
    await storeConfigService.resetForServerChange();
    storeConfigService.setBrand(null, null);
    storeConfigService.setTakingOrders(true);
    catalogService.clear();
    AppConfig.setCompanyCode(company.code);
    await LocalPrefs.setMarketplaceCompany(company.code);
    notifyListeners();
    try {
      authService.applyConfig(await api.getConfig());
      await authService.resolveDefaultStore(api);
      final brand = await api.publicBrand();
      if (brand != null) storeConfigService.setTakingOrders(brand.takingOrders);
    } catch (_) {
      // The shop opens anyway; the home page offers a retry.
    }
    notifyListeners();
  }

  /// Back to the company list.
  Future<void> leave(ApiClient api, OrderFlowController flow) async {
    flow.reset();
    await authService.logout(api);
    await storeConfigService.resetForServerChange();
    storeConfigService.setTakingOrders(true);
    catalogService.clear();
    AppConfig.setCompanyCode('');
    await LocalPrefs.setMarketplaceCompany(null);
    notifyListeners();
  }
}

final marketplaceService = MarketplaceService();
