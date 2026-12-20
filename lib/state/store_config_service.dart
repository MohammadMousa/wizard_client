import 'package:flutter/material.dart';

import '../services/local_prefs.dart';
import '../models/shop_brand.dart';
import '../utils/locale_name.dart';
import '../theme/company_themes.dart';
import 'theme_service.dart';

/// Per-device store binding and system app config (app name from server properties).
/// storeId null = not configured yet; never use 0 as a sentinel here.
///
/// storeName, storeCurrency, and appName are in-memory only — always
/// re-resolved at runtime via resolveDefaultStore / _applySession.
class StoreConfigService extends ChangeNotifier {
  int? _storeId;
  String? _storeName; // kept for legacy callers
  Map<String, dynamic>?
      _storeDisplayName; // {"en": "...", "ar": "..."} — bilingual
  String? _storeSlug;
  String? _storeCurrency;
  Map<String, dynamic>? _appName; // {"en": "Wizard", "ar": "واحة"}

  StoreConfigService(this._storeId);

  int? get storeId => _storeId;
  String? get storeName => _storeName;
  Map<String, dynamic>? get storeDisplayName => _storeDisplayName;

  /// The URL-safe slug (`stores.name`). Always use this for API calls.
  String? get storeSlug => _storeSlug;
  String? get storeCurrency => _storeCurrency;
  Map<String, dynamic>? get appName => _appName;

  void setStoreId(int id, {bool persist = true}) {
    if (_storeId == id) return;
    _storeId = id;
    if (persist) LocalPrefs.setStoreId(id);
    notifyListeners();
  }

  void setStore(int id,
      {String? name,
      Map<String, dynamic>? displayName,
      String? slug,
      String? currency,
      bool persist = true}) {
    _storeId = id;
    if (displayName != null) {
      _storeDisplayName = displayName;
      _storeName = null;
    } else if (name != null) {
      _storeName = name;
    }
    if (slug != null) _storeSlug = slug;
    _storeCurrency = currency;
    if (persist) LocalPrefs.setStoreId(id);
    notifyListeners();
  }

  /// Updates the active store in-memory only — never writes to LocalPrefs.
  /// Use this for session switches and startup resolution; only "Make Default"
  /// in the store picker should ever write to LocalPrefs.
  void applySessionStore(int id,
      {String? name,
      Map<String, dynamic>? displayName,
      String? slug,
      String? currency}) {
    _storeId = id;
    if (displayName != null) {
      _storeDisplayName = displayName;
      _storeName = null;
    } else if (name != null) {
      _storeName = name;
    }
    if (slug != null) _storeSlug = slug;
    if (currency != null) _storeCurrency = currency;
    notifyListeners();
  }

  /// Forgets everything tied to the previous server (store binding, names,
  /// currency) — ids from one backend mean nothing on another.
  Future<void> resetForServerChange() async {
    _storeId = null;
    _storeName = null;
    _storeDisplayName = null;
    _storeSlug = null;
    _storeCurrency = null;
    _appName = null;
    await LocalPrefs.clearStoreIds();
    notifyListeners();
  }

  /// Organization property prices_exclude_vat: true means the prices in
  /// quote/order lines are net ("exc VAT"); anything else (the default) means
  /// they include VAT. Only a label — the amounts come ready from the server.
  /// False for a company without VAT: price labels say nothing about VAT.
  /// Taken from the latest quote, so it also works signed out.
  bool _vatEnabled = true;
  bool get vatEnabled => _vatEnabled;

  void setVatEnabled(bool value) {
    if (_vatEnabled == value) return;
    _vatEnabled = value;
    notifyListeners();
  }

  bool _pricesExcludeVat = false;
  bool get pricesExcludeVat => _pricesExcludeVat;

  void setPricesExcludeVat(bool value) {
    if (_pricesExcludeVat == value) return;
    _pricesExcludeVat = value;
    notifyListeners();
  }

  void setAppName(Map<String, dynamic> nameMap) {
    _appName = nameMap;
    notifyListeners();
  }

  /// The shop's own brand (name in each language, logo address), read once
  /// at startup for the company this deployment sells for. Takes the place
  /// of the app name in the header, footer and browser tab.
  Map<String, dynamic>? _brandName;
  String? _brandLogoUrl;
  String? get brandLogoUrl => _brandLogoUrl;

  /// False while the shop takes no online orders (the server gives no reason).
  bool takingOrders = true;

  void setTakingOrders(bool value) {
    if (takingOrders == value) return;
    takingOrders = value;
    notifyListeners();
  }

  /// The company's chosen look; null is Wizard's own.
  String? themeKey;

  void setThemeKey(String? key) {
    themeService.setCompanyDefault(CompanyTheme.defaultMode(key));
    if (themeKey == key) return;
    themeKey = key;
    notifyListeners();
  }

  void applyBrand(ShopBrand brand) {
    setBrand(brand.name, brand.logoUrl);
    setTakingOrders(brand.takingOrders);
    setThemeKey(brand.themeKey);
    LocalPrefs.setCompanyThemeKey(brand.themeKey);
  }

  void setBrand(Map<String, dynamic>? name, String? logoUrl) {
    _brandName = name;
    _brandLogoUrl = logoUrl;
    notifyListeners();
  }

  /// The name to show for the shop in [lang]: its brand, else the app
  /// name from the server's settings, else '' (callers say "Wizard").
  String shopName(String lang) {
    final brand = localeName(_brandName, lang);
    return brand.isNotEmpty ? brand : localeName(_appName, lang);
  }
}

const _dartDefineStoreId = int.fromEnvironment('STORE_ID', defaultValue: 0);

final storeConfigService =
    StoreConfigService(_dartDefineStoreId == 0 ? null : _dartDefineStoreId);
