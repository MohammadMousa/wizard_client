import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/address.dart';
import '../models/cart_item.dart';
import '../models/quote.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/auth_service.dart';
import '../state/order_flow_controller.dart';
import '../state/locale_service.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../widgets/shop_closed_note.dart';
import '../utils/bidi.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import '../services/local_prefs.dart';
import '../utils/shipping.dart';
import 'address_form_screen.dart';
import 'addresses_screen.dart';
import '../widgets/category_art.dart';
import '../widgets/page_column.dart';

/// Normal-mode (online ordering) checkout: choose pickup or delivery, pick
/// the address, review the totals and place the order. Shopping mode never
/// comes here — its cart creates the order itself.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  List<Address> _addresses = [];
  bool _loading = true;
  bool _placing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    // Online ordering needs an account: anonymous customers sign in first
    // and come back here.
    if (!authService.isLoggedIn) {
      Navigator.of(context).pushReplacementNamed(
        Routes.login,
        arguments: Routes.checkout,
      );
      return;
    }
    final flow = context.read<OrderFlowController>();
    if (flow.cart.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    try {
      _addresses =
          await context.read<ApiClient>().getAddresses(authService.token!);
      // Pickup is the default choice; an address that was picked earlier
      // and has since been removed is dropped.
      flow.shippingMethod ??= LocalPrefs.defaultShippingMethod ?? 'PICKUP';
      if (flow.addressId != null &&
          !_addresses.any((a) => a.id == flow.addressId)) {
        await flow.setAddress(null);
      }
      if (flow.addressId == null && _addresses.isNotEmpty) {
        final def = _addresses.firstWhere((a) => a.isDefault,
            orElse: () => _addresses.first);
        await flow.setAddress(def.id);
      } else {
        await flow.setAddress(flow.addressId); // fresh quote with options
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Address? _selected(OrderFlowController flow) {
    for (final a in _addresses) {
      if (a.id == flow.addressId) return a;
    }
    return null;
  }

  String _reasonText(AppLocalizations l10n, String? reason,
      {double? minimumAmount}) {
    switch (reason) {
      case 'ADDRESS_REQUIRED':
        return l10n.shipAddressRequired;
      case 'LOCATION_NOT_COVERED':
        return l10n.shipLocationNotCovered;
      case 'BELOW_MINIMUM':
        return minimumAmount == null
            ? l10n.shipNotAvailable
            : l10n.shipBelowMinimum(formatMoney(
                minimumAmount, storeConfigService.storeCurrency));
      case 'DISABLED':
        return l10n.shipDisabled;
      default:
        return l10n.shipNotAvailable;
    }
  }

  String _methodTitle(AppLocalizations l10n, String m) =>
      m == 'PICKUP' ? l10n.shipPickup : l10n.shipFree;

  String _methodHint(AppLocalizations l10n, String m) =>
      m == 'PICKUP' ? l10n.shipPickupHint : l10n.shipFreeHint;

  Future<void> _reloadAddresses() async {
    try {
      final list =
          await context.read<ApiClient>().getAddresses(authService.token!);
      if (mounted) setState(() => _addresses = list);
    } on ApiException catch (_) {}
  }

  Future<void> _addAddress() async {
    final saved = await Navigator.of(context).push<Address>(
        MaterialPageRoute(builder: (_) => const AddressFormScreen()));
    if (saved == null || !mounted) return;
    await _reloadAddresses();
    if (mounted) await context.read<OrderFlowController>().setAddress(saved.id);
  }

  Future<void> _pickAddress() async {
    final picked = await Navigator.of(context).push<Address>(MaterialPageRoute(
        builder: (_) => const AddressesScreen(pickMode: true)));
    await _reloadAddresses();
    if (!mounted) return;
    final flow = context.read<OrderFlowController>();
    if (picked != null) {
      await flow.setAddress(picked.id);
    } else if (flow.addressId != null &&
        !_addresses.any((a) => a.id == flow.addressId)) {
      await flow.setAddress(null);
    }
  }

  /// Choosing delivery: use the default address straight away so the option
  /// becomes available; with no address saved, ask for one.
  Future<void> _chooseDelivery(OrderFlowController flow) async {
    flow.setShippingMethod('FREE_SHIPPING');
    if (flow.addressId == null) {
      if (_addresses.isEmpty) {
        await _addAddress();
      } else {
        final def = _addresses.firstWhere((a) => a.isDefault,
            orElse: () => _addresses.first);
        await flow.setAddress(def.id);
      }
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _place() async {
    final l10n = AppLocalizations.of(context)!;
    final flow = context.read<OrderFlowController>();
    final nav = Navigator.of(context);
    setState(() => _placing = true);
    try {
      // Always name the method the screen shows: where pickup is off, an
      // order without one is refused.
      final options = flow.quote?.shippingOptions;
      if (options != null) {
        final method = effectiveShipping(options, flow.shippingMethod)?.method;
        if (method != null) flow.setShippingMethod(method);
      }
      final order = await flow.checkout();
      if (!mounted) return;
      nav.pushReplacementNamed(Routes.invoice, arguments: order.orderId);
    } on ShippingNotAvailableException catch (e) {
      _snack(e.reason == null
          ? l10n.shipErrNotAvailable
          : _reasonText(l10n, e.reason, minimumAmount: e.minimumAmount));
      await flow.setAddress(flow.addressId); // refresh the options
    } on CouponRejectedException catch (e) {
      await flow.removeCoupon();
      _snack(e.message);
    } on StoreNotTakingOrdersException {
      if (mounted) _snack(AppLocalizations.of(context)!.storeNotTakingOrders);
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack(l10n.couponErrGeneric);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final flow = context.watch<OrderFlowController>();
    final quote = flow.quote;
    final currency = context.watch<StoreConfigService>().storeCurrency;
    final options = quote?.shippingOptions;
    final current = options == null
        ? null
        : effectiveShipping(options, flow.shippingMethod);
    final method = current?.method ?? flow.shippingMethod ?? 'PICKUP';
    final shippingAmount = current?.amount ?? 0.0;
    final selectedAddress = _selected(flow);
    final delivery = method == 'FREE_SHIPPING';
    final canPlace = !_placing &&
        context.watch<StoreConfigService>().takingOrders &&
        !flow.busy &&
        quote != null &&
        quote.total > 0 &&
        (options == null || (current?.available ?? false));

    // The customer's choices: delivery method and address.
    final choices = <Widget>[
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(_error!,
              style: TextStyle(color: scheme.error)),
        ),
      Text(l10n.checkoutDeliveryTitle,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (options == null)
        Text(l10n.shipUnavailableNotice,
            style: TextStyle(color: scheme.error))
      else if (options.every((o) => o.switchedOff))
        Text(l10n.shipNoneAvailable,
            style: TextStyle(color: scheme.error))
      else
        for (final o in options.where((o) => !o.switchedOff))
          _MethodCard(
            title: _methodTitle(l10n, o.method),
            hint: o.available ||
                    o.reason == 'ADDRESS_REQUIRED'
                ? _methodHint(l10n, o.method)
                : _reasonText(l10n, o.reason,
                    minimumAmount: o.minimumAmount),
            note: !o.available &&
                    o.reason == 'ADDRESS_REQUIRED' &&
                    method == o.method
                ? l10n.shipAddressRequired
                : null,
            amount: o.amount > 0
                ? formatMoney(o.amount, currency)
                : l10n.shipFreeAmount,
            selected: method == o.method,
            // ADDRESS_REQUIRED is solved by this very
            // screen, so it stays tappable.
            enabled: o.available ||
                o.reason == 'ADDRESS_REQUIRED',
            onTap: () => o.requiresAddress
                ? _chooseDelivery(flow)
                : flow.setShippingMethod(o.method),
          ),
      if (delivery) ...[
        const SizedBox(height: 16),
        Text(l10n.checkoutAddressTitle,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Card(
          elevation: 0,
          color: scheme.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (selectedAddress != null) ...[
                  Text(
                    isolate(selectedAddress.label.isNotEmpty
                        ? selectedAddress.label
                        : selectedAddress.city),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(isolate(selectedAddress.summary)),
                  if (selectedAddress.phone.isNotEmpty)
                    Text(isolate(selectedAddress.phone),
                        style:
                            TextStyle(color: scheme.outline)),
                ] else
                  Text(l10n.checkoutNoAddress,
                      style: TextStyle(color: scheme.outline)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (_addresses.isNotEmpty)
                      OutlinedButton(
                          onPressed: _pickAddress,
                          child: Text(
                              l10n.checkoutChangeAddress)),
                    OutlinedButton.icon(
                        onPressed: _addAddress,
                        icon: const Icon(
                            Icons.add_location_alt_outlined,
                            size: 18),
                        label:
                            Text(l10n.checkoutAddAddress)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ];
    final Widget? totals = quote == null
        ? null
        : _Totals(
          l10n: l10n,
          currency: currency,
          subtotal: quote.itemsTotal,
          offersDiscount: quote.discountAmount -
              (quote.coupon?.discountAmount ?? 0),
          couponCode: quote.coupon?.code,
          couponDiscount: quote.coupon?.discountAmount ?? 0,
          shipping: options == null ? null : shippingAmount,
          tax: quote.vatEnabled ? quote.tax : null,
          taxIncluded: !context
              .read<StoreConfigService>()
              .pricesExcludeVat,
          total: quote.total,
        );
    final Widget placeButton = SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: canPlace ? _place : null,
        child: _placing
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: Colors.white))
            : Text(l10n.checkoutPlaceOrder,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
      ),
    );

    // Leaving while the order is being created would leave the invoice that
    // follows with nothing behind it.
    return PopScope(
      canPop: !_placing,
      child: Scaffold(
      appBar: AppBar(title: Text(l10n.checkoutTitle)),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(l10n.checkoutCreating,
                      style: TextStyle(color: scheme.outline)),
                ],
              ),
            )
          : SafeArea(
              child: LayoutBuilder(
                builder: (context, box) => box.maxWidth >= _wideCheckout
                    // Wide screens: choices on the left; the order, its
                    // totals and the button in a card that stays in view.
                    ? Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                      24, 24, 12, 24),
                                  children: [const ShopClosedNote(
                                      padding: EdgeInsets.only(bottom: 12)), ...choices],
                                ),
                              ),
                              SizedBox(
                                width: 400,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                      12, 24, 24, 24),
                                  child: _OrderCard(
                                    items: flow.cart,
                                    quote: quote,
                                    currency: currency,
                                    totals: totals,
                                    button: placeButton,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : PageColumn(
                        child: Column(
                          children: [
                            Expanded(
                              child: ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  ...choices,
                                  const SizedBox(height: 20),
                                  if (totals != null) totals,
                                ],
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              child: placeButton,
                            ),
                          ],
                        ),
                      ),
              ),
            ),
    ),
    );
  }
}

/// From this width the checkout shows two columns.
const _wideCheckout = 900.0;

/// The wide checkout's right column: what is being ordered, the totals and
/// the button, in one card that stays in view while the choices scroll.
class _OrderCard extends StatelessWidget {
  final List<CartItem> items;
  final Quote? quote;
  final String? currency;
  final Widget? totals;
  final Widget button;

  const _OrderCard({
    required this.items,
    required this.quote,
    required this.currency,
    required this.totals,
    required this.button,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = WizardColors.of(context);
    final lang = localeService.locale.languageCode;
    return Card(
      elevation: 0,
      color: c.sheet2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.cartItems(items.fold<int>(0, (s, x) => s + x.quantity)),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final item in items)
              _orderLine(context, item, l10n, c, lang),
            if (totals != null) ...[const SizedBox(height: 8), totals!],
            const SizedBox(height: 12),
            button,
          ],
        ),
      ),
    );
  }

  Widget _orderLine(BuildContext context, CartItem item,
      AppLocalizations l10n, WizardColors c, String lang) {
    final line =
        quote?.items.where((l) => l.productId == item.productId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 48,
              height: 48,
              child: ProductThumb(
                  imageResourceId: item.imageResourceId,
                  categoryId: item.categoryId,
                  glyphScale: 0.48),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${item.quantity} × ${item.unitName != null ? '${localeName(item.unitName!, lang)} ' : ''}${localeName(item.name, lang)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                if ((line?.discountAmount ?? 0) > 0)
                  Text(offerLabel(line?.offer, lang, l10n.cartOffer),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.good)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Before discount, as the subtotal adds them; the discount row
          // takes it off.
          Text(line == null ? '—' : formatMoney(line.lineTotal, currency),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  final String title;
  final String hint;
  final String? note;
  final String amount;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _MethodCard({
    required this.title,
    required this.hint,
    required this.note,
    required this.amount,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 8),
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.5)
            : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: selected ? scheme.primary : Colors.transparent, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected ? scheme.primary : scheme.outline),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(hint, style: TextStyle(color: scheme.outline)),
                      if (note != null)
                        Text(note!,
                            style: TextStyle(
                                color: scheme.error,
                                fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Text(amount,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  final AppLocalizations l10n;
  final String? currency;
  final double subtotal;
  final double offersDiscount;
  final String? couponCode;
  final double couponDiscount;
  final double? shipping;
  final double? tax;

  /// Prices include VAT: the tax is already inside the total, so it is shown
  /// under the total as information, not added above it.
  final bool taxIncluded;
  final double total;

  const _Totals({
    required this.l10n,
    required this.currency,
    required this.subtotal,
    required this.offersDiscount,
    required this.couponCode,
    required this.couponDiscount,
    required this.shipping,
    required this.tax,
    required this.taxIncluded,
    required this.total,
  });

  Widget _row(BuildContext context, String label, String value,
      {bool bold = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: bold ? null : scheme.outline,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  fontSize: bold ? 18 : null)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    fontSize: bold ? 18 : null)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _row(context, l10n.cartSubtotal, formatMoney(subtotal, currency)),
            if (offersDiscount > 0)
              _row(context, l10n.cartDiscount,
                  formatMoney(offersDiscount, currency, sign: '-')),
            if (couponCode != null)
              _row(context, '${l10n.couponRowLabel} ($couponCode)',
                  formatMoney(couponDiscount, currency, sign: '-')),
            if (shipping != null)
              _row(
                  context,
                  l10n.shipLabel,
                  shipping! > 0
                      ? formatMoney(shipping!, currency)
                      : l10n.shipFreeAmount),
            if (tax != null && !taxIncluded)
              _row(context, l10n.cartTax, formatMoney(tax!, currency)),
            const Divider(),
            _row(context, l10n.cartTotal, formatMoney(total, currency),
                bold: true),
            if (tax != null && taxIncluded)
              _row(context, l10n.vatIncluded, formatMoney(tax!, currency)),
          ],
        ),
      ),
    );
  }
}
