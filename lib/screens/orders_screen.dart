import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/auth_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../theme/brand.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../web_layout/web_orders.dart';
import '../utils/money.dart';
import '../utils/reorder.dart';
import '../widgets/head_sheet.dart';
import '../widgets/wizard_bottom_nav.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _scrollController = ScrollController();
  List<WizardOrder> _orders = [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  static const _pageSize = 10;
  String? _error;
  int? _lastStoreId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reload whenever the active store changes (Rule §14: store switch resets store-scoped state).
    final storeId = context.watch<StoreConfigService>().storeId
        ?? authService.sessionStoreId;
    if (storeId != _lastStoreId) {
      _lastStoreId = storeId;
      if (authService.isLoggedIn) _loadOrders();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 100 &&
        !_loadingMore &&
        _hasMore &&
        !_loading) {
      _loadMore();
    }
  }

  // Always send the current storeId so switching stores fetches that store's
  // orders regardless of what the backend session last recorded (Rule §14).
  int? get _storeId =>
      context.read<StoreConfigService>().storeId ?? authService.sessionStoreId;

  Future<void> _loadOrders() async {
    final token = authService.token;
    if (token == null) return;
    final storeId = _storeId;
    setState(() {
      _loading = true;
      _error = null;
      _page = 0;
      _hasMore = true;
      _orders = [];
    });
    try {
      final orders = await context
          .read<ApiClient>()
          .getOrderHistory(token, storeId: storeId, page: 0, size: _pageSize);
      if (mounted) {
        setState(() {
          _orders = orders;
          _hasMore = orders.length == _pageSize;
          _page = 1;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load orders.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final token = authService.token;
    if (token == null) return;
    final storeId = _storeId;
    setState(() => _loadingMore = true);
    try {
      final more = await context
          .read<ApiClient>()
          .getOrderHistory(token, storeId: storeId, page: _page, size: _pageSize);
      if (mounted) {
        setState(() {
          _orders.addAll(more);
          _hasMore = more.length == _pageSize;
          _page++;
        });
      }
    } catch (_) {
      // Non-fatal — user can scroll up/down to retry
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _cancelOrder(String orderId) async {
    final token = authService.token;
    if (token == null) return;
    try {
      await context.read<ApiClient>().cancelOrder(token, orderId);
      await _loadOrders();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.orderCancelFailed)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final loggedIn = authService.isLoggedIn;
    final branch = localeName(
        context.watch<StoreConfigService>().storeDisplayName,
        localeService.locale.languageCode);

    Widget message(String text, {String? action, VoidCallback? onAction}) =>
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.ink2)),
              if (action != null) ...[
                const SizedBox(height: 18),
                FilledButton(onPressed: onAction, child: Text(action)),
              ],
            ]),
          ),
        );

    final Widget body;
    if (!loggedIn) {
      body = message(l10n.ordersLoginPrompt,
          action: l10n.profileLogin,
          onAction: () => Navigator.of(context).pushNamed(Routes.login));
    } else if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = message(l10n.browseLoadError,
          action: l10n.browseRetry, onAction: _loadOrders);
    } else if (_orders.isEmpty) {
      body = message(l10n.ordersEmpty,
          action: l10n.browseProducts,
          onAction: () => openSection(context, BottomNavTab.browse));
    } else {
      body = RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView.separated(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          itemCount: _orders.length + (_hasMore ? 1 : 0),
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            if (i == _orders.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final order = _orders[i];
            return _OrderCard(
              key: ValueKey('${order.orderId}-${order.status}'),
              order: order,
              onTap: () => Navigator.of(context)
                  .pushNamed(Routes.invoice, arguments: order.orderId),
              onCancel: order.status == 'CREATED'
                  ? () => _cancelOrder(order.orderId)
                  : null,
            );
          },
        ),
      );
    }

    if (isWebLayout(context)) {
      return WebOrders(
        branch: branch,
        orders: loggedIn && !_loading && _error == null ? _orders : const [],
        message: loggedIn && !_loading && _error == null && _orders.isNotEmpty
            ? null
            : body,
        onLoadMore: _hasMore && !_loadingMore && !_loading ? _loadMore : null,
        onRefresh: loggedIn && !_loading ? _loadOrders : null,
        onCancel: _cancelOrder,
      );
    }

    return Scaffold(
      bottomNavigationBar: const WizardBottomNav(current: BottomNavTab.orders),
      body: HeadSheet(
        header: PageHeader(
          title: l10n.yourOrders,
          subtitle: branch.isEmpty ? null : l10n.ordersFromBranch(branch),
          trailing: loggedIn && !_loading
              ? IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: _loadOrders)
              : null,
        ),
        body: body,
      ),
    );
  }
}

/// One order: number and status, date and what was in it, total and "order
/// again". The history has no lines, so each card reads its own order.
class _OrderCard extends StatefulWidget {
  final WizardOrder order;
  final VoidCallback onTap;
  final VoidCallback? onCancel;
  const _OrderCard(
      {super.key, required this.order, required this.onTap, this.onCancel});

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  late WizardOrder _order = widget.order;

  @override
  void initState() {
    super.initState();
    if (_order.items.isEmpty) _loadLines();
  }

  Future<void> _loadLines() async {
    try {
      final full =
          await context.read<ApiClient>().getOrder(widget.order.orderId);
      if (mounted) setState(() => _order = full);
    } catch (_) {
      // The card still shows number, status and total.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    final lang = localeService.locale.languageCode;
    final order = widget.order;
    final (Color back, Color fore, String status) = switch (order.status) {
      'PAID' => (c.goodBg, c.good, l10n.invoicePaid),
      'PENDING' => (Brand.warnBg, Brand.warn, l10n.invoicePending),
      'CANCELLED' => (c.sheet2, c.ink3, l10n.invoiceCancelled),
      _ => (
          Brand.warnBg,
          Brand.warn,
          order.cashOnDelivery ? l10n.codStatus : l10n.invoiceUnpaid
        ),
    };
    final created =
        DateTime.tryParse(order.createdAt ?? _order.createdAt ?? '');
    final names = _order.items.map((i) {
      final name = localeName(i.name, lang).trim();
      return i.quantity > 1 ? '$name ×${i.quantity}' : name;
    }).join(', ');

    return Material(
      color: c.sheet,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.rule)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                      order.displayId != null
                          ? '#${order.displayId}'
                          : order.orderId.substring(0, 8),
                      style: Brand.display(context, size: 16)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                      color: back, borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.circle, size: 7, color: fore),
                    const SizedBox(width: 6),
                    Text(status,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: fore)),
                  ]),
                ),
              ]),
              const SizedBox(height: 6),
              if (created != null)
                Text(
                    DateFormat.MMMd(lang).add_jm().format(created.toLocal()),
                    style: TextStyle(fontSize: 13, color: c.ink2)),
              if (names.isNotEmpty)
                Text(names,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.ink2)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: Text(formatMoney(order.total, order.currency),
                      style: Brand.display(context, size: 16)),
                ),
                if (widget.onCancel != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: c.bad),
                    onPressed: widget.onCancel,
                    child: Text(l10n.commonCancel),
                  ),
                const SizedBox(width: 4),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: c.ink,
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  onPressed: _order.items.isEmpty
                      ? null
                      : () {
                          addOrderToCart(
                              context.read<OrderFlowController>(), _order);
                          openSection(context, BottomNavTab.cart);
                        },
                  child: Text(l10n.orderAgain),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
