import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/auth_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../state/theme_service.dart';
import '../config/app_config.dart';
import '../theme/brand.dart';
import '../widgets/company_chip.dart';
import '../widgets/notice_bell.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import '../widgets/user_avatar.dart';
import '../widgets/profile_sheet.dart';
import '../widgets/wizard_bottom_nav.dart';
import 'web_cart_panel.dart';

const double _maxPage = 1560;

double _gutter(double width) => width < railFrom ? 18 : 32;

/// The web page's frame: the site header, a hero that scrolls away, one sheet
/// holding the page and the live cart, and the footer. The cart becomes a
/// drawer when there is no room beside the page.
class WebShell extends StatefulWidget {
  /// Home or Orders: which header link is marked.
  final BottomNavTab current;
  final Widget hero;

  /// The sheet's page. It scrolls inside; [footer] goes at its very end.
  final Widget Function(Widget footer) body;

  final TextEditingController search;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearch;

  /// Open the cart drawer on arrival.
  final bool openCart;

  const WebShell({
    super.key,
    required this.current,
    required this.hero,
    required this.body,
    required this.search,
    required this.searchFocus,
    required this.onSearch,
    this.openCart = false,
  });

  @override
  State<WebShell> createState() => _WebShellState();
}

class _WebShellState extends State<WebShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    if (widget.openCart) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scaffold.currentState?.openEndDrawer());
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// "/" jumps to the search box from anywhere but another text field.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.character != '/') return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }
    widget.searchFocus.requestFocus();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final cartBeside = width >= cartColumnFrom;
    final gutter = _gutter(width);

    return Scaffold(
      key: _scaffold,
      endDrawer: cartBeside
          ? null
          : Drawer(
              width: width < 400 ? width : 400,
              backgroundColor: c.sheet,
              shape: const RoundedRectangleBorder(),
              child: const SafeArea(child: WebCartPanel(closable: true)),
            ),
      body: Column(
        children: [
          _Header(
            current: widget.current,
            search: widget.search,
            searchFocus: widget.searchFocus,
            onSearch: widget.onSearch,
            onCart: cartBeside
                ? null
                : () => _scaffold.currentState?.openEndDrawer(),
          ),
          Expanded(
            child: NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverToBoxAdapter(
                  child: ColoredBox(
                    color: c.topbar,
                    child: _Centered(
                      gutter: gutter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 28, 0, 28),
                        child: widget.hero,
                      ),
                    ),
                  ),
                ),
              ],
              body: Stack(
                children: [
                  // The plum continues behind the sheet's rounded top.
                  PositionedDirectional(
                      top: 0,
                      start: 0,
                      end: 0,
                      height: 34,
                      child: ColoredBox(color: c.topbar)),
                  _Centered(
                    gutter: gutter,
                    child: Material(
                      color: c.sheet,
                      clipBehavior: Clip.antiAlias,
                      elevation: 2,
                      shadowColor: const Color(0x3324172F),
                      borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(34),
                          topEnd: Radius.circular(14)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: widget.body(const _Footer())),
                          if (cartBeside) ...[
                            VerticalDivider(width: 1, color: c.rule),
                            const SizedBox(width: 356, child: WebCartPanel()),
                          ],
                        ],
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

class _Centered extends StatelessWidget {
  final double gutter;
  final Widget child;
  const _Centered({required this.gutter, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        heightFactor: null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxPage),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  final BottomNavTab current;
  final TextEditingController search;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearch;
  final VoidCallback? onCart;

  const _Header({
    required this.current,
    required this.search,
    required this.searchFocus,
    required this.onSearch,
    required this.onCart,
  });

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final width = MediaQuery.sizeOf(context).width;
    final roomy = width >= railFrom;
    final lang = localeService.locale.languageCode;
    final cfg = context.watch<StoreConfigService>();
    final auth = context.watch<AuthService>();
    auth.loadFirstName(context.read<ApiClient>());
    final letter = auth.avatarLetter;
    final app = cfg.shopName(lang);
    final logo = cfg.brandLogoUrl;
    final branch = localeName(cfg.storeDisplayName, lang);
    final translucent = Colors.white.withValues(alpha: 0.08);

    Widget tool(Widget child, VoidCallback onTap, String tip) => Tooltip(
          message: tip,
          child: Material(
            color: translucent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minWidth: 40),
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        );

    Widget link(BottomNavTab tab, String text) => InkWell(
          onTap: () => openSection(context, tab),
          child: Container(
            height: 68,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: tab == current ? c.saffron : Colors.transparent,
                      width: 3)),
            ),
            child: Text(text,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: tab == current
                        ? Colors.white
                        : c.headMuted)),
          ),
        );

    final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.transparent, width: 3));

    return Material(
      color: c.topbar,
      child: SafeArea(
        bottom: false,
        child: _Centered(
          gutter: _gutter(width),
          child: SizedBox(
            height: 68,
            child: Row(children: [
              InkWell(
                onTap: () => openSection(context, BottomNavTab.home),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  // The shop's logo; the Wizard mark when it has none or
                  // it cannot be loaded.
                  if (logo != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(logo,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                              Icons.auto_awesome,
                              color: c.saffron,
                              size: 24)),
                    )
                  else
                    Icon(Icons.auto_awesome, color: c.saffron, size: 24),
                  if (roomy) ...[
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(app.isEmpty ? l10n.appTitle : app,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Brand.display(context,
                              size: 21, color: Colors.white)),
                    ),
                  ],
                ]),
              ),
              SizedBox(width: roomy ? 20 : 12),
              if (AppConfig.isMarketplace && AppConfig.companyCode.isNotEmpty) ...[
                CompanyChip(compact: !roomy),
                SizedBox(width: roomy ? 20 : 12),
              ],
              if (roomy && branch.isNotEmpty) ...[
                tool(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.place_outlined, size: 18, color: c.saffron),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(branch,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Brand.display(context,
                              size: 14,
                              weight: FontWeight.w600,
                              color: Colors.white)),
                    ),
                    const Icon(Icons.keyboard_arrow_down,
                        size: 16, color: Colors.white),
                  ]),
                  () => Navigator.of(context).pushNamed(Routes.storePicker),
                  l10n.storePickerTitle,
                ),
                const SizedBox(width: 20),
              ],
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: 600, maxHeight: 46),
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: search,
                      builder: (_, value, __) => TextField(
                        controller: search,
                        focusNode: searchFocus,
                        onChanged: onSearch,
                        textAlignVertical: TextAlignVertical.center,
                        style: TextStyle(color: Brand.searchInk(context)),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          filled: true,
                          fillColor: Brand.searchFill(context),
                          hintText: l10n.searchProducts,
                          hintStyle:
                              const TextStyle(color: Color(0xFF7B7290)),
                          prefixIcon: const Icon(Icons.search,
                              color: Color(0xFF7B7290)),
                          suffixIcon: value.text.isEmpty
                              ? (roomy ? const _SlashKey() : null)
                              : TextButton(
                                  onPressed: () {
                                    search.clear();
                                    onSearch('');
                                    searchFocus.requestFocus();
                                  },
                                  child: Text(l10n.searchClear,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: c.plum2)),
                                ),
                          enabledBorder: border,
                          focusedBorder: border.copyWith(
                              borderSide:
                                  BorderSide(color: c.saffron, width: 3)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (roomy) ...[
                const SizedBox(width: 16),
                link(BottomNavTab.home, l10n.navShop),
                link(BottomNavTab.orders, l10n.navOrders),
              ],
              const SizedBox(width: 12),
              if (!roomy) ...[
                tool(
                    const Icon(Icons.receipt_long_outlined,
                        size: 20, color: Colors.white),
                    () => openSection(context, BottomNavTab.orders),
                    l10n.navOrders),
                const SizedBox(width: 8),
              ],
              if (auth.isLoggedIn) ...[
                tool(const NoticeBell(), () {}, l10n.noticesTitle),
                const SizedBox(width: 8),
              ],
              tool(
                  Icon(
                      Theme.of(context).brightness == Brightness.dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 20,
                      color: c.topbarInk),
                  () => themeService.toggle(Theme.of(context).brightness),
                  l10n.themeButton),
              const SizedBox(width: 8),
              tool(
                  Text(lang == 'ar' ? 'English' : 'العربية',
                      style: TextStyle(
                          fontSize: 13, color: c.topbarInk)),
                  () => localeService.setLocale(
                      lang == 'ar' ? const Locale('en') : const Locale('ar')),
                  l10n.settingsLanguage),
              if (onCart != null) ...[
                const SizedBox(width: 8),
                _CartButton(onTap: onCart!, showTotal: roomy),
              ],
              const SizedBox(width: 8),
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
                    radius: 20,
                    resourceId: auth.avatarResourceId,
                    letter: letter,
                    background: c.saffron,
                    foreground: c.onSaffron,
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SlashKey extends StatelessWidget {
  const _SlashKey();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
                color: WizardColors.of(context).ground,
                borderRadius: BorderRadius.circular(5)),
            child: Text('/',
                style: TextStyle(
                    fontSize: 11, color: WizardColors.of(context).ink2)),
          ),
        ),
      );
}

class _CartButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool showTotal;
  const _CartButton({required this.onTap, required this.showTotal});

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final ink = c.onSaffron;
    final l10n = AppLocalizations.of(context)!;
    final flow = context.watch<OrderFlowController>();
    final currency = context.watch<StoreConfigService>().storeCurrency;
    final count = flow.cart.fold<int>(0, (s, x) => s + x.quantity);
    final total = flow.quote?.total;
    return Tooltip(
      message: l10n.yourCart,
      child: Material(
        color: c.saffron,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.shopping_bag_outlined, size: 20, color: ink),
              const SizedBox(width: 6),
              Text('$count',
                  style: Brand.display(context, size: 14, color: ink)),
              if (showTotal && count > 0 && total != null) ...[
                const SizedBox(width: 10),
                Text(formatMoney(total, currency),
                    style: Brand.display(context, size: 14, color: ink)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final cfg = context.watch<StoreConfigService>();
    final shop = cfg.shopName(lang);
    final names = [
      shop.isEmpty ? l10n.appTitle : shop,
      localeName(cfg.storeDisplayName, lang),
    ].where((x) => x.isNotEmpty).join(', ');
    return Container(
      width: double.infinity,
      color: c.topbar,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 6,
        children: [
          Text(names,
              style: TextStyle(fontSize: 13, color: c.headMuted)),
          if (cfg.vatEnabled && !cfg.pricesExcludeVat)
            Text(l10n.pricesIncludeVat,
                style: TextStyle(fontSize: 13, color: c.headMuted)),
        ],
      ),
    );
  }
}
