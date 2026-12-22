import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../state/catalog_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../config/app_config.dart';
import '../theme/brand.dart';
import '../widgets/company_chip.dart';
import '../widgets/notice_bell.dart';
import '../widgets/shop_closed_note.dart';
import '../utils/last_order.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../web_layout/web_shop.dart';
import '../utils/reorder.dart';
import '../widgets/user_avatar.dart';
import '../widgets/cart_bar.dart';
import '../widgets/category_art.dart';
import '../widgets/head_sheet.dart';
import '../widgets/product_tile.dart';
import '../widgets/profile_sheet.dart';
import '../widgets/wizard_bottom_nav.dart';

/// Home: the branch and search in the plum header; then "order again" and a
/// first set of products.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _shown = 6;

  List<Product>? _products;
  bool _failed = false;
  WizardOrder? _last;
  int? _storeId;
  String? _token;
  late final OrderFlowController _flow = context.read<OrderFlowController>();
  int _seenOrders = 0;

  void _onOrderPlaced() {
    if (_flow.ordersPlaced == _seenOrders) return;
    _seenOrders = _flow.ordersPlaced;
    final store = _storeId;
    if (mounted && store != null) _loadLastOrder(store, _token);
  }

  @override
  void initState() {
    super.initState();
    storeConfigService.addListener(_refresh);
    authService.addListener(_refresh);
    _seenOrders = _flow.ordersPlaced;
    _flow.addListener(_onOrderPlaced);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    storeConfigService.removeListener(_refresh);
    authService.removeListener(_refresh);
    _flow.removeListener(_onOrderPlaced);
    super.dispose();
  }

  /// Reloads what a change of branch or account makes stale.
  void _refresh() {
    if (!mounted) return;
    final store = storeConfigService.storeId;
    final token = authService.token;
    final storeChanged = store != _storeId;
    final tokenChanged = token != _token;
    _storeId = store;
    _token = token;
    if (store == null) {
      // Another company's branch is gone; its products must not linger.
      if (storeChanged && _products != null) setState(() => _products = null);
      return;
    }
    if (storeChanged) {
      catalogService.load(context.read<ApiClient>(), store);
      _loadProducts(store);
    }
    if (storeChanged || tokenChanged) _loadLastOrder(store, token);
  }

  Future<void> _loadProducts(int store) async {
    setState(() {
      _products = null;
      _failed = false;
    });
    try {
      final page = await context
          .read<ApiClient>()
          .getProducts(storeId: store, size: _shown);
      if (mounted && store == _storeId) {
        setState(() => _products = page.products);
      }
    } catch (_) {
      if (mounted && store == _storeId) setState(() => _failed = true);
    }
  }

  Future<void> _loadLastOrder(int store, String? token) async {
    setState(() => _last = null);
    if (token == null) return;
    final order = await fetchLastOrder(context.read<ApiClient>(), token, store);
    if (mounted && store == _storeId && token == _token) {
      setState(() => _last = order);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isWebLayout(context)) return const WebShop();
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final last = _last;
    final products = _products;

    return Scaffold(
      bottomNavigationBar: const WizardBottomNav(current: BottomNavTab.home),
      body: Stack(children: [
        HeadSheet(
          header: const _HomeHeader(),
          body: CustomScrollView(slivers: [
            const SliverToBoxAdapter(
                child: ShopClosedNote(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 0))),
            if (last != null && last.items.isNotEmpty)
              SliverToBoxAdapter(child: _OrderAgain(order: last)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(l10n.homeProducts,
                        style: Brand.display(context, size: 19)),
                  ),
                  TextButton(
                    onPressed: () =>
                        openSection(context, BottomNavTab.browse),
                    child: Text(l10n.seeAll,
                        style: TextStyle(
                            color: c.plum2, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
            if (products == null || products.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: _failed
                        ? OutlinedButton(
                            onPressed: () => _loadProducts(_storeId!),
                            child: Text(l10n.browseRetry))
                        : products == null && _storeId != null
                            ? const CircularProgressIndicator()
                            : _storeId == null
                                ? OutlinedButton(
                                    onPressed: () => Navigator.of(context)
                                        .pushNamed(Routes.storePicker),
                                    child: Text(l10n.storePickerTitle))
                                : Text(l10n.browseEmpty,
                                    style: TextStyle(color: c.ink2)),
                  ),
                ),
              )
            else
              ProductSliverGrid(products: products),
            // Room for the floating cart bar.
            const SliverToBoxAdapter(child: SizedBox(height: 92)),
          ]),
        ),
        const Align(
            alignment: Alignment.bottomCenter, child: FloatingCartBar()),
      ]),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final cfg = context.watch<StoreConfigService>();
    final auth = context.watch<AuthService>();
    auth.loadFirstName(context.read<ApiClient>());
    final letter = auth.avatarLetter;
    final branch = localeName(cfg.storeDisplayName, lang);
    final app = localeName(cfg.appName, lang);
    final title = branch.isNotEmpty
        ? branch
        : app.isNotEmpty
            ? app
            : l10n.appTitle;
    final translucent = Colors.white.withValues(alpha: 0.12);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () =>
                      Navigator.of(context).pushNamed(Routes.storePicker),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          color: translucent,
                          borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.place_outlined,
                          size: 20, color: c.saffron),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Brand.display(context,
                              size: 17, color: Colors.white)),
                    ),
                    const Icon(Icons.keyboard_arrow_down,
                        size: 18, color: Colors.white),
                  ]),
                ),
              ),
            ),
            const NoticeBell(),
            TextButton(
              onPressed: () => localeService.setLocale(
                  lang == 'ar' ? const Locale('en') : const Locale('ar')),
              child: Text(lang == 'ar' ? 'EN' : 'عربي',
                  style: TextStyle(color: WizardColors.of(context).headMuted)),
            ),
            const SizedBox(width: 4),
            Tooltip(
              message: l10n.profileTitle,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const ProfileSheet(),
                ),
                child: UserAvatar(
                  radius: 22,
                  resourceId: auth.avatarResourceId,
                  letter: letter,
                  background: translucent,
                  foreground: Colors.white,
                ),
              ),
            ),
          ]),
          if (AppConfig.isMarketplace && AppConfig.companyCode.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Align(
                alignment: AlignmentDirectional.centerStart,
                child: CompanyChip()),
          ],
          const SizedBox(height: 20),
          // Aligned first, so the narrower width can apply and wrap the line.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: Text(l10n.homeHero,
                  style: Brand.display(context,
                      size: 28, color: Colors.white, height: 1.15)),
            ),
          ),
          const SizedBox(height: 14),
          // Looks like the search box; searching happens on Browse.
          Material(
            color: Brand.searchFill(context),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context)
                  .pushNamedAndRemoveUntil(Routes.search, (r) => r.isFirst),
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  const Icon(Icons.search, color: Color(0xFF7B7290)),
                  const SizedBox(width: 10),
                  Text(l10n.searchProducts,
                      style: const TextStyle(color: Color(0xFF7B7290))),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderAgain extends StatelessWidget {
  final WizardOrder order;
  const _OrderAgain({required this.order});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final names =
        order.items.map((i) => localeName(i.name, lang).trim()).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: c.sheet2, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: const SizedBox(
                width: 44,
                height: 44,
                child: ProductThumb(
                    imageResourceId: null,
                    categoryId: null,
                    glyphScale: 0.55)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.orderAgain,
                    style: Brand.display(context, size: 15)),
                Text(names,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.ink2)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14))),
            onPressed: () =>
                addOrderToCart(context.read<OrderFlowController>(), order),
            child: Text(l10n.addAll),
          ),
        ]),
      ),
    );
  }
}
