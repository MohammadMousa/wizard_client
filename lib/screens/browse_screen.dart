import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/product.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/catalog_service.dart';
import '../state/locale_service.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../web_layout/web_shop.dart';
import '../widgets/cart_bar.dart';
import '../widgets/head_sheet.dart';
import '../widgets/product_tile.dart';
import '../widgets/wizard_bottom_nav.dart';

/// Search and categories in one place.
class BrowseScreen extends StatefulWidget {
  final int? categoryId;
  final String? searchQuery;

  /// Opened from Home's search box: start typing at once.
  final bool focusSearch;

  const BrowseScreen(
      {super.key,
      this.categoryId,
      this.searchQuery,
      this.focusSearch = false});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  static const _pageSize = 20;

  late final _search = TextEditingController(text: widget.searchQuery ?? '');
  final _scroll = ScrollController();
  Timer? _debounce;
  late int? _categoryId = widget.categoryId;
  final List<Product> _products = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;
  int? _storeId;
  // Bumped on every new query so a slow older reply cannot overwrite a newer one.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    storeConfigService.addListener(_onStoreChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onStoreChanged());
  }

  @override
  void dispose() {
    storeConfigService.removeListener(_onStoreChanged);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    final id = storeConfigService.storeId;
    if (!mounted || id == null || id == _storeId) return;
    if (_storeId != null) _categoryId = null;
    _storeId = id;
    catalogService.load(context.read<ApiClient>(), id);
    _reload();
  }

  Future<void> _reload() async {
    final gen = ++_generation;
    setState(() {
      _products.clear();
      _page = 0;
      _hasMore = false;
      _error = null;
    });
    await _loadPage(gen);
  }

  Future<void> _loadPage(int gen) async {
    final store = _storeId;
    if (store == null) return;
    setState(() => _loading = true);
    final api = context.read<ApiClient>();
    final q = _search.text.trim();
    try {
      final result = q.isNotEmpty
          ? await api.searchProducts(
              q: q, storeId: store, page: _page, size: _pageSize)
          : await api.getProducts(
              storeId: store,
              page: _page,
              size: _pageSize,
              categoryId: _categoryId);
      if (!mounted || gen != _generation) return;
      setState(() {
        _products.addAll(result.products);
        _hasMore = result.hasMore;
        _page++;
      });
    } catch (e) {
      if (mounted && gen == _generation) {
        setState(() => _error = e is ApiException
            ? e.message
            : AppLocalizations.of(context)!.browseLoadError);
      }
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _onScroll() {
    if (_loading || !_hasMore || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 500) _loadPage(_generation);
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
    setState(() {});
  }

  void _pickCategory(int? id) {
    _debounce?.cancel();
    _search.clear();
    _categoryId = id;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (isWebLayout(context)) {
      return WebShop(
          categoryId: widget.categoryId,
          searchQuery: widget.searchQuery,
          focusSearch: widget.focusSearch);
    }
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: 2));

    return Scaffold(
      bottomNavigationBar: const WizardBottomNav(current: BottomNavTab.browse),
      body: Stack(children: [
        HeadSheet(
          header: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: TextField(
              controller: _search,
              autofocus: widget.focusSearch,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: Brand.searchInk(context)),
              decoration: InputDecoration(
                hintText: l10n.searchProducts,
                hintStyle: const TextStyle(color: Color(0xFF7B7290)),
                fillColor: Brand.searchFill(context),
                filled: true,
                prefixIcon:
                    const Icon(Icons.search, color: Color(0xFF7B7290)),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close,
                            color: Color(0xFF7B7290)),
                        onPressed: () {
                          _search.clear();
                          _reload();
                        }),
                enabledBorder: border(Colors.transparent),
                focusedBorder: border(c.saffron),
              ),
            ),
          ),
          body: CustomScrollView(controller: _scroll, slivers: [
            SliverToBoxAdapter(child: _chips(l10n)),
            if (_products.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: _loading
                        ? const CircularProgressIndicator()
                        : Column(children: [
                            Text(_error ?? l10n.browseNoMatch,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: c.ink2)),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              OutlinedButton(
                                  onPressed: _reload,
                                  child: Text(l10n.browseRetry)),
                            ],
                          ]),
                  ),
                ),
              )
            else
              ProductSliverGrid(products: List.of(_products)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 92),
                child: !_hasMore
                    ? null
                    : Center(
                        child: _loading
                            ? const CircularProgressIndicator()
                            // Also covers a first page too short to scroll.
                            : TextButton(
                                onPressed: () => _loadPage(_generation),
                                child: Text(l10n.browseLoadMore)),
                      ),
              ),
            ),
          ]),
        ),
        const Align(
            alignment: Alignment.bottomCenter, child: FloatingCartBar()),
      ]),
    );
  }

  Widget _chips(AppLocalizations l10n) {
    final c = WizardColors.of(context);
    final catalog = context.watch<CatalogService>();
    final lang = localeService.locale.languageCode;
    final entries = [
      (null as int?, l10n.catalogAll),
      for (final x in catalog.categories)
        if (x.productCount != 0) (x.id as int?, localeName(x.name, lang)),
    ];
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (id, label) = entries[i];
          final on = _search.text.isEmpty && _categoryId == id;
          return Material(
            color: on ? c.plum : c.sheet2,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _pickCategory(id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                          color: catalog.colorOf(id, c.allHue),
                          borderRadius: BorderRadius.circular(4))),
                  const SizedBox(width: 8),
                  Text(label,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: on ? c.onPlum : c.ink2)),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}
