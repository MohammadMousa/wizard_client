import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../state/catalog_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/product_feed.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/last_order.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../utils/reorder.dart';
import '../widgets/shop_closed_note.dart';
import '../widgets/product_tile.dart';
import '../widgets/wizard_bottom_nav.dart';
import 'web_shell.dart';

/// The wide shop: categories, the product grid and the live cart on one page.
class WebShop extends StatefulWidget {
  final int? categoryId;
  final String? searchQuery;
  final bool focusSearch;
  final bool openCart;

  const WebShop({
    super.key,
    this.categoryId,
    this.searchQuery,
    this.focusSearch = false,
    this.openCart = false,
  });

  @override
  State<WebShop> createState() => _WebShopState();
}

class _WebShopState extends State<WebShop> {
  late final ProductFeed _feed = ProductFeed(context.read<ApiClient>(),
      categoryId: widget.categoryId, query: widget.searchQuery);
  late final _search = TextEditingController(text: widget.searchQuery ?? '');
  final _searchFocus = FocusNode();
  Timer? _debounce;

  int? _allCount;
  WizardOrder? _last;
  int? _storeId;
  String? _token;
  late final OrderFlowController _flow = context.read<OrderFlowController>();
  int _seenOrders = 0;

  void _onOrderPlaced() {
    if (_flow.ordersPlaced == _seenOrders) return;
    _seenOrders = _flow.ordersPlaced;
    final store = _storeId;
    if (mounted && store != null) _loadLast(store, _token);
  }

  @override
  void initState() {
    super.initState();
    storeConfigService.addListener(_refresh);
    authService.addListener(_refresh);
    _seenOrders = _flow.ordersPlaced;
    _flow.addListener(_onOrderPlaced);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refresh();
      if (widget.focusSearch) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    storeConfigService.removeListener(_refresh);
    authService.removeListener(_refresh);
    _flow.removeListener(_onOrderPlaced);
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    final store = storeConfigService.storeId;
    final token = authService.token;
    final storeChanged = store != _storeId;
    final tokenChanged = token != _token;
    _storeId = store;
    _token = token;
    if (store == null) return;
    if (storeChanged) {
      final api = context.read<ApiClient>();
      catalogService.load(api, store);
      _feed.setStore(store);
      _loadCount(api, store);
    }
    if (storeChanged || tokenChanged) _loadLast(store, token);
  }

  Future<void> _loadCount(ApiClient api, int store) async {
    try {
      final count = await api.getAllProductCount(storeId: store);
      if (mounted && store == _storeId) setState(() => _allCount = count);
    } catch (_) {}
  }

  Future<void> _loadLast(int store, String? token) async {
    setState(() => _last = null);
    if (token == null) return;
    final order = await fetchLastOrder(context.read<ApiClient>(), token, store);
    if (mounted && store == _storeId && token == _token) {
      setState(() => _last = order);
    }
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 350), () => _feed.search(text));
  }

  void _pick(int? id) {
    _debounce?.cancel();
    _search.clear();
    _feed.pickCategory(id);
  }

  void _reorder(WizardOrder order) {
    addOrderToCart(context.read<OrderFlowController>(), order);
    if (MediaQuery.sizeOf(context).width < cartColumnFrom) {
      openSection(context, BottomNavTab.cart);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = localeService.locale.languageCode;
    final branch = localeName(
        context.watch<StoreConfigService>().storeDisplayName, lang);
    return WebShell(
      current: BottomNavTab.home,
      search: _search,
      searchFocus: _searchFocus,
      onSearch: _onSearch,
      openCart: widget.openCart,
      hero: _Hero(
          branch: branch,
          last: _last,
          onAgain: _last == null ? null : () => _reorder(_last!)),
      body: (footer) => ListenableBuilder(
          listenable: _feed, builder: (context, _) => _catalog(footer)),
    );
  }

  List<(int?, String, int?)> _entries(AppLocalizations l10n) {
    final lang = localeService.locale.languageCode;
    return [
      (null, l10n.catalogAll, _allCount),
      for (final x in context.watch<CatalogService>().categories)
        if (x.productCount != 0)
          (x.id, localeName(x.name, lang), x.productCount),
    ];
  }

  Widget _catalog(Widget footer) {
    final l10n = AppLocalizations.of(context)!;
    final c = WizardColors.of(context);
    final rail = MediaQuery.sizeOf(context).width >= railFrom;
    final entries = _entries(l10n);
    final searching = _feed.query.isNotEmpty;
    final current =
        entries.where((e) => e.$1 == _feed.categoryId).firstOrNull;
    final title = searching
        ? l10n.resultsFor(_feed.query)
        : current?.$2 ?? l10n.catalogAll;
    // A search has no total until its last page has arrived.
    final count = searching
        ? (_feed.hasMore || _feed.loading ? null : _feed.products.length)
        : current?.$3;

    final grid = NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 600) {
          _feed.loadMore();
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(rail ? 4 : 20, 28, 28, 18),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Brand.display(context, size: 26)),
                  if (count != null)
                    Text(l10n.productCount(count),
                        style: TextStyle(color: c.ink2, fontSize: 14)),
                ],
              ),
            ),
          ),
          if (!rail) SliverToBoxAdapter(child: _chips(entries)),
          if (_feed.products.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(60),
                child: Center(
                  child: _feed.loading
                      ? const CircularProgressIndicator()
                      : _storeId == null
                          ? OutlinedButton(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(Routes.storePicker),
                              child: Text(l10n.storePickerTitle))
                          : Column(children: [
                              Text(
                                  _feed.error == null
                                      ? l10n.browseNoMatch
                                      : _feed.error!.isEmpty
                                          ? l10n.browseLoadError
                                          : _feed.error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: c.ink2)),
                              if (_feed.error != null) ...[
                                const SizedBox(height: 12),
                                OutlinedButton(
                                    onPressed: _feed.reload,
                                    child: Text(l10n.browseRetry)),
                              ],
                            ]),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsetsDirectional.fromSTEB(rail ? 4 : 20, 0, 28, 0),
              sliver: SliverLayoutBuilder(builder: (context, box) {
                const gap = 16.0;
                const smallest = 176.0;
                final columns = ((box.crossAxisExtent + gap) /
                        (smallest + gap))
                    .floor()
                    .clamp(2, 8);
                final width =
                    (box.crossAxisExtent - gap * (columns - 1)) / columns;
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: ProductTile.heightFor(width),
                    crossAxisSpacing: gap,
                    mainAxisSpacing: gap,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => ProductTile(product: _feed.products[i]),
                    childCount: _feed.products.length,
                  ),
                );
              }),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 36),
              child: !_feed.hasMore
                  ? null
                  : Center(
                      child: _feed.loading
                          ? const CircularProgressIndicator()
                          : TextButton(
                              onPressed: _feed.loadMore,
                              child: Text(l10n.browseLoadMore))),
            ),
          ),
          // At the very end of the catalog.
          if (!_feed.hasMore)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                  alignment: Alignment.bottomCenter, child: footer),
            ),
        ],
      ),
    );

    if (!rail) return grid;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 216, child: _rail(entries)),
        Expanded(child: grid),
      ],
    );
  }

  bool _selected(int? id) => _feed.query.isEmpty && _feed.categoryId == id;

  Widget _rail(List<(int?, String, int?)> entries) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final catalog = context.read<CatalogService>();
    return ListView(
      primary: false,
      padding: const EdgeInsetsDirectional.fromSTEB(28, 28, 20, 28),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(l10n.navCategories,
              style: TextStyle(fontSize: 12, color: c.ink3)),
        ),
        for (final (id, label, count) in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: _selected(id) ? c.plum : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _pick(id),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(children: [
                    Container(
                        width: 4,
                        height: 20,
                        decoration: BoxDecoration(
                            color: catalog.colorOf(id, c.allHue),
                            borderRadius: BorderRadius.circular(4))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(label,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: _selected(id) ? c.onPlum : c.ink2)),
                    ),
                    if (count != null)
                      Text('$count',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _selected(id)
                                  ? c.onPlum.withValues(alpha: 0.75)
                                  : c.ink3)),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _chips(List<(int?, String, int?)> entries) {
    final c = WizardColors.of(context);
    final catalog = context.read<CatalogService>();
    return SizedBox(
      height: 60,
      child: ListView.separated(
        primary: false,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (id, label, _) = entries[i];
          return Material(
            color: _selected(id) ? c.plum : c.sheet2,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _pick(id),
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
                          color: _selected(id) ? c.onPlum : c.ink2)),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final String branch;
  final WizardOrder? last;
  final VoidCallback? onAgain;
  const _Hero(
      {required this.branch, required this.last, required this.onAgain});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final big = MediaQuery.sizeOf(context).width >= railFrom;
    final order = last;

    final headline = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: big ? 340 : 280),
          child: Text(l10n.homeHero,
              style: Brand.display(context,
                  size: big ? 44 : 32, color: Colors.white, height: 1.08)),
        ),
        if (branch.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(l10n.heroSubtitle(branch),
                style: TextStyle(color: c.headMuted)),
          ),
        const ShopClosedNote(padding: EdgeInsets.only(top: 14)),
      ],
    );

    final again = order == null
        ? null
        : Container(
            constraints: const BoxConstraints(maxWidth: 440),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border:
                  Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.replay, color: Colors.white),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.orderAgain,
                        style: Brand.display(context,
                            size: 16, color: Colors.white)),
                    Text(
                        order.items
                            .map((i) => localeName(i.name, lang).trim())
                            .join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: c.headMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: c.saffron,
                    foregroundColor: c.onSaffron,
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14))),
                onPressed: onAgain,
                child: Text(l10n.addAll),
              ),
            ]),
          );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 32,
      runSpacing: 18,
      children: [headline, if (again != null) again],
    );
  }
}
