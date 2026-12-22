import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';
import '../state/auth_service.dart';
import '../state/browsing_mode_service.dart';
import '../state/locale_service.dart';
import '../state/order_flow_controller.dart';
import '../services/trace_log.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import '../theme/brand.dart';
import '../widgets/page_column.dart';
import '../widgets/payment_sheet.dart';
import '../utils/money.dart';
import '../utils/bidi.dart';

enum _Phase { loading, loaded, paying, waiting, paid, cancelled }

class InvoiceScreen extends StatefulWidget {
  final String orderId;
  const InvoiceScreen({super.key, required this.orderId});

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  _Phase _phase = _Phase.loading;
  WizardOrder? _order;
  String? _error;

  // Cached in initState, not read fresh in dispose() — same pattern
  // KioskIdleGuard already uses safely; calling context.read() for the
  // first time inside dispose() risks throwing if the element's ancestor
  // chain has already started tearing down by then.
  late final OrderFlowController _flow;

  List<PaymentMethod> _methods = [];
  bool _declined = false;
  String? _declineDetail;
  bool _launchingSession = false;
  String? _sessionError;

  Timer? _pollTimer;
  int _pollAttempts = 0;
  bool _polling = false;
  bool _sheetOpen = false;
  static const _maxPollAttempts = 150; // ~5 min at 2s

  @override
  void initState() {
    super.initState();
    _flow = context.read<OrderFlowController>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOrder());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    // Safety net: if this screen is disposed while still polling (left the
    // flow some way other than _pollOnce/_cancelWaiting reaching one of
    // their own end states), paymentInProgress would otherwise stay stuck
    // true forever, permanently blocking cart's KioskIdleGuard even after
    // leaving payment entirely.
    _flow.setPaymentInProgress(false);
    super.dispose();
  }

  Future<void> _loadOrder() async {
    setState(() {
      _phase = _Phase.loading;
      _error = null;
    });
    try {
      final order =
          await context.read<ApiClient>().getOrder(widget.orderId);
      if (!mounted) return;
      _order = order;
      if (order.status == 'PAID') {
        _onPaid(order);
      } else if (order.status == 'CANCELLED') {
        if (mounted) setState(() => _phase = _Phase.cancelled);
      } else if (order.status == 'PENDING') {
        // Payment session already started in a previous screen visit — resume
        // polling. Same suspension as _payWithRedirect's own poll start —
        // cart's still-alive KioskIdleGuard needs to stay suspended for this
        // resumed wait too, cleared in _pollOnce/_cancelWaiting same as before.
        if (mounted) {
          setState(() => _phase = _Phase.waiting);
          _pollAttempts = 0;
          context.read<OrderFlowController>().setPaymentInProgress(true);
          _pollTimer =
              Timer.periodic(const Duration(seconds: 2), (_) => _pollOnce());
        }
      } else {
        await _loadMethods();
        if (mounted) setState(() => _phase = _Phase.loaded);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadMethods() async {
    try {
      final mode = browsingModeService.mode.name.toUpperCase();
      final storeId =
          authService.sessionStoreId ?? storeConfigService.storeId;
      _methods = await context
          .read<ApiClient>()
          .getPaymentMethods(mode: mode, storeId: storeId);
    } catch (_) {
      // Show methods as empty — user will see "no methods" state
    }
  }

  void _onPaid(WizardOrder order) {
    _order = order;
    TraceLog.log('Invoice: order ${order.orderId} PAID via ${order.paymentMethod ?? "unknown"}');
    // Every payment path funnels through here — the single choke point to
    // keep OrderFlowController.order in sync, which KioskIdleGuard reads to
    // suspend its own timer once paid. pay()/refreshOrder() already do this
    // for simulated/redirect flows; terminal payment resolves its own
    // paid order locally and never touches the controller otherwise.
    context.read<OrderFlowController>().setOrder(order);
    setState(() => _phase = _Phase.paid);
  }

  void _resetAndGoHome() {
    context.read<OrderFlowController>().reset();
    if (mounted) {
      goHomeKeepingLanding(Navigator.of(context));
    }
  }

  // ── Simulated payment ────────────────────────────────────────────────────────

  Future<void> _paySimulated(
      {required String method, required String outcome}) async {
    if (_phase == _Phase.paying) return;
    setState(() {
      _phase = _Phase.paying;
      _declined = false;
    });
    final flow = context.read<OrderFlowController>();
    // See _handleTerminal's identical call for why this matters: cart's
    // KioskIdleGuard is still alive underneath this screen the whole time
    // (see app_router.dart) — without suspending it, its idle countdown
    // firing mid-payment redirects home while this await is still in
    // flight, corrupting Navigator state.
    flow.setPaymentInProgress(true);
    try {
      final result =
          await flow.pay(
              method: method,
              simulateOutcome: outcome,
              forOrder: widget.orderId);
      if (!mounted) return;
      if (result.paid) {
        _onPaid(result.order);
      } else {
        TraceLog.log('Invoice: simulated payment declined: ${result.detail}');
        setState(() {
          _phase = _Phase.loaded;
          _declined = true;
          _declineDetail = result.detail;
        });
      }
    } catch (e) {
      // Say why instead of silently showing the unpaid invoice again.
      if (mounted) {
        setState(() {
          _phase = _Phase.loaded;
          _sessionError = e is ApiException
              ? e.message
              : AppLocalizations.of(context)!.paymentDeclined;
        });
      }
    } finally {
      flow.setPaymentInProgress(false);
    }
  }

  // ── Redirect payment ────────────────────────────────────────────────────

  Future<void> _payWithRedirect(PaymentMethod method) async {
    // Guard against double-tap: the onTap closure captures _launchingSession at
    // build time, so a second tap before the rebuild sees the old false value.
    // Reading the live field here (single-threaded Dart) catches it.
    if (_launchingSession) return;
    setState(() {
      _launchingSession = true;
      _sessionError = null;
    });
    final flow = context.read<OrderFlowController>();
    try {
      final session = await flow.createPaymentSession(
          provider: method.key,
          providerMode: method.provider,
          forOrder: widget.orderId);

      if (!mounted) return;

      // REDIRECT provider (Stripe, MyFatoorah, or any other hosted checkout
      // the backend has configured): show whatever redirectUrl it returns, in
      // a sheet on phones and in the browser elsewhere.
      final url = Uri.parse(session.redirectUrl);
      final inSheet = paymentSheetSupported;
      if (!inSheet) {
        final launched =
            await launchUrl(url, mode: LaunchMode.externalApplication);
        if (!launched) throw Exception('launch failed');
        if (!mounted) return;
      }
      setState(() {
        _launchingSession = false;
        _phase = _Phase.waiting;
      });
      _pollAttempts = 0;
      // Can poll for up to _maxPollAttempts * 2s (~5 min) waiting on a
      // customer's external browser/app — see _handleTerminal's identical
      // comment for why cart's still-alive KioskIdleGuard needs suspending
      // for the whole span, not just this function call. Cleared in every
      // place polling can end: _pollOnce's paid/exhausted branches and
      // _cancelWaiting, not here — this call starts it, it doesn't own
      // when it ends.
      flow.setPaymentInProgress(true);
      _pollTimer =
          Timer.periodic(const Duration(seconds: 2), (_) => _pollOnce());
      if (inSheet) _openPaymentSheet(url);
    } catch (e) {
      if (mounted) {
        setState(() {
          _launchingSession = false;
          _sessionError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _chooseCashOnDelivery() async {
    if (_launchingSession) return;
    setState(() {
      _launchingSession = true;
      _sessionError = null;
    });
    final l10n = AppLocalizations.of(context)!;
    try {
      final order = await context
          .read<OrderFlowController>()
          .chooseCashOnDelivery(forOrder: widget.orderId);
      if (mounted) setState(() => _order = order);
    } on UnknownApiException catch (e) {
      if (mounted) {
        setState(() => _sessionError =
            e.statusCode == 400 ? l10n.codUnavailable : e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() =>
            _sessionError = e is ApiException ? e.message : l10n.codUnavailable);
      }
    } finally {
      if (mounted) setState(() => _launchingSession = false);
    }
  }

  void _openPaymentSheet(Uri url) {
    setState(() => _sheetOpen = true);
    showPaymentSheet(context, url).whenComplete(() async {
      // Already false when the sheet was closed by us, on payment.
      if (!mounted || !_sheetOpen) return;
      _sheetOpen = false;
      // The customer may close it just after paying: ask once more before
      // offering to pay again.
      await _pollOnce();
      if (mounted && _phase == _Phase.waiting) _cancelWaiting();
    });
  }

  void _closePaymentSheet() {
    if (!_sheetOpen) return;
    _sheetOpen = false;
    Navigator.of(context).pop();
  }

  Future<void> _pollOnce() async {
    // One question at a time, so a slow answer can't report "paid" twice.
    if (_polling) return;
    _polling = true;
    _pollAttempts++;
    final flow = context.read<OrderFlowController>();
    try {
      final order = await flow.refreshOrder(forOrder: widget.orderId);
      if (order.status == 'PAID') {
        _pollTimer?.cancel();
        flow.setPaymentInProgress(false);
        if (mounted) {
          _closePaymentSheet();
          _onPaid(order);
        }
        return;
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
    // No time limit while the customer still has the payment page open.
    if (_pollAttempts >= _maxPollAttempts && !_sheetOpen && mounted) {
      _pollTimer?.cancel();
      flow.setPaymentInProgress(false);
      setState(() => _phase = _Phase.loaded);
    }
  }

  void _cancelWaiting() {
    _pollTimer?.cancel();
    context.read<OrderFlowController>().setPaymentInProgress(false);
    setState(() => _phase = _Phase.loaded);
  }

  void _shareInvoice(WizardOrder order) {
    final url = order.invoiceUrl ??
        Uri.base.resolve('#/invoice/${order.orderId}').toString();
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 16, 24, MediaQuery.of(ctx).padding.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(l10n.shareInvoice,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            _ShareOption(
              icon: Icons.chat_outlined,
              label: 'WhatsApp',
              color: const Color(0xFF25D366),
              onTap: () async {
                Navigator.of(ctx).pop();
                final waUrl = Uri.parse(
                    'https://wa.me/?text=${Uri.encodeComponent(url)}');
                await launchUrl(waUrl,
                    mode: LaunchMode.externalApplication);
              },
            ),
            const SizedBox(height: 8),
            _ShareOption(
              icon: Icons.send_outlined,
              label: 'Telegram',
              color: const Color(0xFF2AABEE),
              onTap: () async {
                Navigator.of(ctx).pop();
                final tgUrl = Uri.parse(
                    'https://t.me/share/url?url=${Uri.encodeComponent(url)}');
                await launchUrl(tgUrl,
                    mode: LaunchMode.externalApplication);
              },
            ),
            const SizedBox(height: 8),
            _ShareOption(
              icon: Icons.copy_outlined,
              label: l10n.shareCopyLink,
              color: scheme.outline,
              onTap: () {
                Clipboard.setData(ClipboardData(text: url));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.shareLinkCopied),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // Guards against a double tap starting two payment attempts for the same
  // order. Checked and set synchronously before any await. Reset once the
  // attempt actually finishes (success, decline, cancel) so a retry works.
  bool _methodHandling = false;

  // ── Demo card payment ───────────────────────────────────────────────────────

  /// The demo method as a card payment: a short card form, filled with a test
  /// card, then the demo charge. The card details stay on this screen; only
  /// the method and the outcome go to the server. The decline test card
  /// (4000 0000 0000 0002) shows a declined payment.
  void _showDemoCardSheet(PaymentMethod method) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final lang = localeService.locale.languageCode;
    final label = localeName(method.displayName, lang)
        .let((s) => s.isEmpty ? method.key : s);
    final order = _order;
    final currency = storeConfigService.storeCurrency ?? order?.currency;
    final number = TextEditingController(text: '4111 1111 1111 1111');
    final expiry = TextEditingController(text: '12/28');
    final cvv = TextEditingController(text: '123');
    InputDecoration field(String text) => InputDecoration(
          labelText: text,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          isDense: true,
        );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 16, 24, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(children: [
                  const Icon(Icons.credit_card),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(label,
                        style: Theme.of(ctx)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 16),
                // Card details are left to right in both languages.
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(children: [
                    TextField(
                        controller: number,
                        keyboardType: TextInputType.number,
                        decoration: field(l10n.demoCardNumber)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: TextField(
                            controller: expiry,
                            keyboardType: TextInputType.datetime,
                            decoration: field(l10n.demoCardExpiry)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                            controller: cvv,
                            keyboardType: TextInputType.number,
                            obscureText: true,
                            decoration: field(l10n.demoCardCvv)),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Icon(Icons.info_outline, size: 16, color: scheme.outline),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(l10n.demoCardNote,
                        style:
                            TextStyle(fontSize: 12, color: scheme.outline)),
                  ),
                ]),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  onPressed: () {
                    final decline = number.text.replaceAll(' ', '') ==
                        '4000000000000002';
                    Navigator.of(ctx).pop();
                    if (_methodHandling) return;
                    _methodHandling = true;
                    _paySimulated(
                            method: method.key,
                            outcome: decline ? 'FAIL' : 'SUCCESS')
                        .whenComplete(() => _methodHandling = false);
                  },
                  child: Text(
                      order == null
                          ? l10n.payConfirm
                          : l10n.demoCardPay(
                              formatMoney(order.total, currency)),
                      style: const TextStyle(fontSize: 16)),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(l10n.commonCancel),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      number.dispose();
      expiry.dispose();
      cvv.dispose();
    });
  }

  IconData _iconForMethod(PaymentMethod method) {
    if (method.provider == 'TERMINAL') return Icons.contactless_outlined;
    return switch (method.key) {
      'simulated' => Icons.credit_card, // the demo card payment
      'stripe' => Icons.credit_card,
      'myfatoorah' => Icons.account_balance_outlined,
      'cash_on_delivery' => Icons.payments_outlined,
      _ => method.provider == 'REDIRECT'
          ? Icons.open_in_browser_outlined
          : Icons.payment_outlined,
    };
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Shopping is self-service with no previous screen to return to; normal
    // mode always allows back.
    final bool blockBack = browsingModeService.mode == BrowsingMode.shopping;

    return PopScope(
      canPop: !blockBack,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.invoiceTitle),
          leading: blockBack ? null : const BackButton(),
          automaticallyImplyLeading: false,
          actions: blockBack
              ? [
                  TextButton(
                    onPressed: _resetAndGoHome,
                    child: Text(l10n.invoiceNewOrder),
                  ),
                  const SizedBox(width: 8),
                ]
              : null,
        ),
        body: PageColumn(child: switch (_phase) {
        _Phase.loading => _error != null
            ? _buildError(l10n)
            : const Center(child: CircularProgressIndicator()),
        _Phase.loaded => _buildInvoice(l10n),
        _Phase.paying =>
          const Center(child: CircularProgressIndicator()),
        _Phase.waiting => _buildWaiting(l10n),
        _Phase.paid => _buildPaid(l10n),
        _Phase.cancelled => _buildCancelled(l10n),
      }),
      ),
    );
  }

  Widget _buildError(AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Brand.bad, size: 56),
            const SizedBox(height: 16),
            Text(_error ?? 'Error', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton(onPressed: _loadOrder, child: Text(l10n.browseRetry)),
          ],
        ),
      ),
    );
  }

  Widget _buildCancelled(AppLocalizations l10n) {
    final order = _order;
    final scheme = Theme.of(context).colorScheme;
    final currency = storeConfigService.storeCurrency ?? order?.currency;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.errorContainer.withOpacity(0.4),
            ),
            child: Icon(Icons.cancel_outlined, color: scheme.error, size: 56),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.invoiceCancelled,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.error,
                ),
          ),
          if (order != null) ...[
            const SizedBox(height: 8),
            Text(
              order.displayId != null
                  ? '${l10n.invoiceOrderNum} #${order.displayId}'
                  : order.orderId.substring(0, 8),
              style: TextStyle(color: scheme.outline),
            ),
            const SizedBox(height: 24),
            _InvoiceHeaderCard(order: order, currency: currency, l10n: l10n),
            const SizedBox(height: 16),
            _CollapsibleItems(order: order, currency: currency, l10n: l10n),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _resetAndGoHome,
              child: Text(l10n.invoiceNewOrder),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoice(AppLocalizations l10n) {
    final order = _order;
    if (order == null) return const Center(child: CircularProgressIndicator());
    final scheme = Theme.of(context).colorScheme;
    final lang = localeService.locale.languageCode;
    final currency = storeConfigService.storeCurrency ?? order.currency;
    final isNormal = browsingModeService.mode == BrowsingMode.normal;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Invoice header card
          _InvoiceHeaderCard(order: order, currency: currency, l10n: l10n),
          const SizedBox(height: 16),

          // Errors
          if (_declined) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.cancel_outlined, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _declineDetail ?? l10n.paymentDeclined,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_sessionError != null) ...[
            Text(_sessionError!,
                style: const TextStyle(color: Brand.bad)),
            const SizedBox(height: 12),
          ],

          if (order.cashOnDelivery) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.local_shipping_outlined,
                    color: scheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.codPlacedTitle,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimaryContainer)),
                        const SizedBox(height: 4),
                        Text(l10n.codPlacedBody,
                            style: TextStyle(color: scheme.onPrimaryContainer)),
                      ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          // Payment method selection label
          if (!order.cashOnDelivery)
          Text(
            l10n.invoiceSelectPayment,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),

          // Payment method grid
          if (order.cashOnDelivery)
            const SizedBox.shrink()
          else if (_methods.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(l10n.payNoMethods,
                    style: TextStyle(color: scheme.outline)),
              ),
            )
          else
            Center(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final method in _methods)
                    _PayMethodChip(
                      method: method,
                      icon: _iconForMethod(method),
                      label: localeName(method.displayName, lang)
                          .let((s) => s.isEmpty ? method.key : s),
                      onTap: _launchingSession
                          ? null
                          : () {
                              TraceLog.log(
                                  'Invoice: manual pick ${method.key} (${method.provider})');
                              if (method.isCashOnDelivery) {
                                _chooseCashOnDelivery();
                              } else if (method.provider == 'SIMULATED') {
                                _showDemoCardSheet(method);
                              } else {
                                _payWithRedirect(method);
                              }
                            },
                    ),
                ],
              ),
            ),
          const SizedBox(height: 24),

          // Collapsible items
          _CollapsibleItems(order: order, currency: currency, l10n: l10n),

          // Share row
          if (isNormal) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: Text(l10n.shareInvoice),
              onPressed: () => _shareInvoice(order),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWaiting(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(l10n.payWaiting, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            if (!_sheetOpen)
              Text(
                l10n.payOpenedBrowser,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.outline),
              ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: _pollOnce,
              child: Text(l10n.payCheckNow),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _cancelWaiting, child: Text(AppLocalizations.of(context)!.commonCancel)),
          ],
        ),
      ),
    );
  }

  Widget _buildPaid(AppLocalizations l10n) {
    final order = _order;
    final currency =
        storeConfigService.storeCurrency ?? order?.currency;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Big paid checkmark
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Brand.goodBg,
            ),
            child: const Icon(Icons.check_circle_rounded,
                color: Brand.good, size: 64),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.invoicePaid,
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Brand.good,
                ),
          ),
          if (order != null) ...[
            const SizedBox(height: 24),
            _InvoiceHeaderCard(
              order: order,
              currency: currency,
              l10n: l10n,
              showStatusBadge: false,
            ),
            const SizedBox(height: 16),
            _CollapsibleItems(order: order, currency: currency, l10n: l10n),

          ],

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _resetAndGoHome,
              child: Text(l10n.invoiceNewOrder),
            ),
          ),
          if (order != null && browsingModeService.mode == BrowsingMode.normal) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.share_outlined),
                label: Text(l10n.shareInvoice),
                onPressed: () => _shareInvoice(order),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Invoice header card ───────────────────────────────────────────────────────

class _InvoiceHeaderCard extends StatelessWidget {
  final WizardOrder order;
  final String? currency;
  final AppLocalizations l10n;
  final bool showStatusBadge;

  const _InvoiceHeaderCard({
    required this.order,
    required this.currency,
    required this.l10n,
    this.showStatusBadge = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color statusColor;
    final String statusLabel;
    switch (order.status) {
      case 'PAID':
        statusColor = Brand.good;
        statusLabel = l10n.invoicePaid;
      case 'PENDING':
        statusColor = Brand.warn;
        statusLabel = l10n.invoicePending;
      case 'CANCELLED':
        statusColor = scheme.outline;
        statusLabel = l10n.invoiceCancelled;
      default:
        statusColor = order.cashOnDelivery ? Brand.warn : scheme.error;
        statusLabel =
            order.cashOnDelivery ? l10n.codStatus : l10n.invoiceUnpaid;
    }

    final isNormal = browsingModeService.mode == BrowsingMode.normal;
    final lang = localeService.locale.languageCode;

    final due = order.status == 'PAID' ? 0.0 : order.total;
    final dueColor = due > 0 ? scheme.primary : Brand.good;

    // The amount due, with the PDF download above it when there is one.
    final Widget sideWidget = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (isNormal && order.invoiceUrl != null) ...[
            IconButton.outlined(
              icon: const Icon(Icons.download_outlined),
              iconSize: 28,
              tooltip: l10n.invoiceDownloadPdf,
              onPressed: () async {
                final pdfUri = Uri.parse('${order.invoiceUrl}/pdf?lang=$lang');
                await launchUrl(pdfUri, mode: LaunchMode.externalApplication);
              },
            ),
            const SizedBox(height: 10),
          ],
          Text(
            l10n.invoiceDueLabel,
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
          // One unit: the riyal sign sits at the number's size and colour.
          Text(
            formatMoney(due, currency),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: dueColor,
                  height: 1.1,
                ),
          ),
        ],
      );

    return Card(
      elevation: 0,
      color: scheme.primaryContainer.withOpacity(0.3),
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Info column
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Order number + status badge
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: order.displayId != null
                            ? RichText(
                                text: TextSpan(
                                  style: DefaultTextStyle.of(context).style,
                                  children: [
                                    TextSpan(
                                      text: '${l10n.invoiceOrderNum}  ',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: scheme.outline),
                                    ),
                                    TextSpan(
                                      text: '#${order.displayId}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              )
                            : Text(
                                '#${order.orderId.substring(0, 8).toUpperCase()}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                      ),
                      if (showStatusBadge) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (order.createdAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(order.createdAt!),
                      style: TextStyle(color: scheme.outline, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 10),
                  // Total — small label above the Due amount
                  Row(
                    children: [
                      Text(
                        '${l10n.cartTotal}: ',
                        style: TextStyle(fontSize: 12, color: scheme.outline),
                      ),
                      Text(
                        _formatPrice(order.total, currency),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.outline,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (order.status == 'PAID' &&
                      order.paymentMethod != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      l10n.invoicePaidVia(
                          _displayMethod(order.paymentMethod!, l10n)),
                      style: TextStyle(
                        color: Brand.good,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Amount due and download
            ...[
              const SizedBox(width: 12),
              sideWidget,
            ],
          ],
        ),
      ),
    );
  }
}

String _displayMethod(String key, AppLocalizations l10n) {
  switch (key.toLowerCase()) {
    case 'stripe':
      return 'Stripe';
    case 'myfatoorah':
      return 'MyFatoorah';
    case 'simulated':
      return l10n.payMethodCard; // the demo card payment
    default:
      return key;
  }
}

// ── Collapsible items section ─────────────────────────────────────────────────

class _CollapsibleItems extends StatefulWidget {
  final WizardOrder order;
  final String? currency;
  final AppLocalizations l10n;

  const _CollapsibleItems(
      {required this.order, required this.currency, required this.l10n});

  @override
  State<_CollapsibleItems> createState() => _CollapsibleItemsState();
}

class _CollapsibleItemsState extends State<_CollapsibleItems> {
  bool _expanded = false;
  bool _sized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Open on wide screens, where there is room for the items; the customer
    // can still fold them away.
    if (!_sized) {
      _sized = true;
      _expanded = MediaQuery.sizeOf(context).width >= 900;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = widget.l10n;
    final lang = localeService.locale.languageCode;

    return Card(
      elevation: 0,
      color: scheme.surface,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.receipt_long_outlined,
                      size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.invoiceItems,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${widget.order.items.length}',
                    style: TextStyle(color: scheme.outline, fontSize: 13),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded
                        ? Icons.expand_less
                        : Icons.expand_more,
                    color: scheme.outline,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            for (final item in widget.order.items)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        localeName(item.name, lang)
                            .let((s) => s.isEmpty ? item.name.toString() : s),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    Text(
                      item.unitName != null
                          ? '×${item.unitQuantity} ${localeName(item.unitName!, lang)}'
                          : '×${item.quantity}',
                      style: TextStyle(
                          color: scheme.outline, fontSize: 13),
                    ),
                    const SizedBox(width: 12),
                    if (item.discountAmount > 0) ...[
                      Text(
                        _formatPrice(item.lineTotal, widget.currency),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.outline,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      _formatPrice(
                          item.lineTotal - item.discountAmount, widget.currency),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  // Same reading as checkout: the lines before any discount,
                  // then the discounts and shipping, then the total.
                  _SummaryRow(
                    label: l10n.cartSubtotal,
                    value: _formatPrice(
                        widget.order.items
                            .fold<double>(0, (s, i) => s + i.lineTotal),
                        widget.currency),
                    scheme: scheme,
                  ),
                  const SizedBox(height: 4),
                  // The order's discount includes the coupon's share, so the
                  // offers' part is what is left once the coupon is taken out.
                  if (widget.order.discountAmount -
                          (widget.order.coupon?.discountAmount ?? 0) >
                      0) ...[
                    _SummaryRow(
                      label: l10n.cartDiscount,
                      value: _formatPrice(
                          -(widget.order.discountAmount -
                              (widget.order.coupon?.discountAmount ?? 0)),
                          widget.currency),
                      scheme: scheme,
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (widget.order.coupon != null) ...[
                    _SummaryRow(
                      label:
                          '${l10n.couponRowLabel} (${widget.order.coupon!.code})',
                      value: _formatPrice(
                          -widget.order.coupon!.discountAmount, widget.currency),
                      scheme: scheme,
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (widget.order.shippingMethod != null) ...[
                    _SummaryRow(
                      label: widget.order.shippingMethod == 'PICKUP'
                          ? '${l10n.shipLabel} · ${l10n.shipPickup}'
                          : '${l10n.shipLabel} · ${l10n.shipFree}',
                      value: widget.order.shippingAmount > 0
                          ? _formatPrice(
                              widget.order.shippingAmount, widget.currency)
                          : l10n.shipFreeAmount,
                      scheme: scheme,
                    ),
                    if (widget.order.shippingAddress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            '${l10n.invoiceDeliveryAddress}: ${isolate(widget.order.shippingAddress!.summary)}',
                            style: TextStyle(color: scheme.outline, fontSize: 12),
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                  ],
                  // Prices without VAT: the tax is added before the total.
                  if (widget.order.vatEnabled &&
                      storeConfigService.pricesExcludeVat) ...[
                    _SummaryRow(
                      label: l10n.cartTax,
                      value: _formatPrice(widget.order.tax, widget.currency),
                      scheme: scheme,
                    ),
                  ],
                  const Divider(height: 16),
                  _SummaryRow(
                    label: l10n.cartTotal,
                    value: _formatPrice(widget.order.total, widget.currency),
                    scheme: scheme,
                    bold: true,
                  ),
                  // Prices with VAT: it is already inside the total.
                  if (widget.order.vatEnabled &&
                      !storeConfigService.pricesExcludeVat) ...[
                    const SizedBox(height: 4),
                    _SummaryRow(
                      label: l10n.vatIncluded,
                      value: _formatPrice(widget.order.tax, widget.currency),
                      scheme: scheme,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Payment method chip ───────────────────────────────────────────────────────

class _PayMethodChip extends StatelessWidget {
  final PaymentMethod method;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _PayMethodChip({
    required this.method,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 110,
      height: 88,
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: scheme.onPrimaryContainer, size: 28),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onPrimaryContainer,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Summary row (subtotal / tax / total) ─────────────────────────────────────

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final ColorScheme scheme;
  final bool bold;

  const _SummaryRow({
    required this.label,
    required this.value,
    required this.scheme,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label,
            style: TextStyle(
              color: bold ? scheme.onSurface : scheme.outline,
              fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
              fontSize: bold ? 14 : 13,
            )),
        const Spacer(),
        Text(value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: bold ? 14 : 13,
              color: bold ? scheme.primary : scheme.onSurface,
            )),
      ],
    );
  }
}

// ── Share option row ─────────────────────────────────────────────────────────

class _ShareOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ShareOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 16),
            Text(label,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _formatPrice(double amount, String? currency) {
  return formatMoney(amount, currency);
}


String _formatDate(String iso) {
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  } catch (_) {
    return iso;
  }
}

extension _StringX on String {
  String let(String Function(String) fn) => fn(this);
}
