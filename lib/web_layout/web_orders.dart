import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../theme/brand.dart';
import '../utils/layout.dart';
import '../utils/locale_name.dart';
import '../utils/money.dart';
import '../utils/reorder.dart';
import '../widgets/wizard_bottom_nav.dart';
import 'web_shell.dart';

const double _minTable = 720;

/// Orders on a wide screen: a table in the sheet, the cart still beside it.
class WebOrders extends StatefulWidget {
  final String branch;
  final List<WizardOrder> orders;

  /// Shown instead of the table (signed out, loading, empty, failed).
  final Widget? message;
  final VoidCallback? onLoadMore;
  final VoidCallback? onRefresh;
  final ValueChanged<String> onCancel;

  const WebOrders({
    super.key,
    required this.branch,
    required this.orders,
    required this.message,
    required this.onLoadMore,
    required this.onRefresh,
    required this.onCancel,
  });

  @override
  State<WebOrders> createState() => _WebOrdersState();
}

class _WebOrdersState extends State<WebOrders> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Searching from here goes to the shop with what was typed.
  void _toShop(String text) {
    if (text.trim().isEmpty) return;
    Navigator.of(context).pushNamedAndRemoveUntil(
        Routes.browse, (r) => r.isFirst,
        arguments: {'searchQuery': text});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return WebShell(
      current: BottomNavTab.orders,
      search: _search,
      searchFocus: _searchFocus,
      onSearch: _toShop,
      hero: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.yourOrders,
                  style:
                      Brand.display(context, size: 36, color: Colors.white)),
              if (widget.branch.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l10n.ordersFromBranch(widget.branch),
                      style: TextStyle(color: WizardColors.of(context).headMuted)),
                ),
            ],
          ),
        ),
        if (widget.onRefresh != null)
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: widget.onRefresh),
      ]),
      body: (footer) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 200) {
            widget.onLoadMore?.call();
          }
          return false;
        },
        child: CustomScrollView(slivers: [
          if (widget.message != null)
            SliverToBoxAdapter(
              child: SizedBox(height: 320, child: widget.message),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: LayoutBuilder(builder: (context, box) {
                  final width =
                      box.maxWidth < _minTable ? _minTable : box.maxWidth;
                  // Too narrow for six columns: the table scrolls sideways.
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: width,
                      child: Column(children: [
                        const _HeadRow(),
                        for (final order in widget.orders)
                          _Row(
                            key: ValueKey('${order.orderId}-${order.status}'),
                            order: order,
                            onCancel: order.status == 'CREATED'
                                ? () => widget.onCancel(order.orderId)
                                : null,
                          ),
                      ]),
                    ),
                  );
                }),
              ),
            ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Align(alignment: Alignment.bottomCenter, child: footer),
          ),
        ]),
      ),
    );
  }
}

/// The six columns' shared widths.
Widget _columns(List<Widget> cells) {
  const flex = [8, 13, 22, 12, 10];
  return Row(children: [
    for (var i = 0; i < 5; i++)
      Expanded(
          flex: flex[i],
          child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: cells[i])),
    SizedBox(width: 210, child: cells[5]),
  ]);
}

class _HeadRow extends StatelessWidget {
  const _HeadRow();

  @override
  Widget build(BuildContext context) {
    final c = WizardColors.of(context);
    final l10n = AppLocalizations.of(context)!;
    Widget cell(String text) => Text(text,
        style: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w500, color: c.ink3));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _columns([
        cell(l10n.orderCol),
        cell(l10n.dateCol),
        cell(l10n.itemsCol),
        cell(l10n.totalCol),
        cell(l10n.statusCol),
        const SizedBox(),
      ]),
    );
  }
}

class _Row extends StatefulWidget {
  final WizardOrder order;
  final VoidCallback? onCancel;
  const _Row({super.key, required this.order, required this.onCancel});

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  late WizardOrder _order = widget.order;

  @override
  void initState() {
    super.initState();
    if (_order.items.isEmpty) _loadLines();
  }

  /// The history carries no lines; the order itself does.
  Future<void> _loadLines() async {
    try {
      final full =
          await context.read<ApiClient>().getOrder(widget.order.orderId);
      if (mounted) setState(() => _order = full);
    } catch (_) {}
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

    return InkWell(
      onTap: () => Navigator.of(context)
          .pushNamed(Routes.invoice, arguments: order.orderId),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: c.rule))),
        child: _columns([
          Text(
              order.displayId != null
                  ? '#${order.displayId}'
                  : order.orderId.substring(0, 8),
              style: Brand.display(context, size: 15)),
          Text(created == null
              ? ''
              : DateFormat.MMMd(lang).add_jm().format(created.toLocal())),
          Text(names, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(formatMoney(order.total, order.currency),
              style: Brand.display(context, size: 15)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                  color: back, borderRadius: BorderRadius.circular(99)),
              child: Text(status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: fore)),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (widget.onCancel != null)
              Flexible(
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: c.bad),
                  onPressed: widget.onCancel,
                  child: Text(l10n.commonCancel, maxLines: 1),
                ),
              ),
            const SizedBox(width: 4),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                  foregroundColor: c.ink,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 44)),
              onPressed: _order.items.isEmpty
                  ? null
                  : () {
                      addOrderToCart(
                          context.read<OrderFlowController>(), _order);
                      if (MediaQuery.sizeOf(context).width < cartColumnFrom) {
                        openSection(context, BottomNavTab.cart);
                      }
                    },
              child: Text(l10n.orderAgain, maxLines: 1),
            ),
          ]),
        ]),
      ),
    );
  }
}
