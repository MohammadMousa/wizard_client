import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../screens/camera_scan_screen.dart';
import '../services/api_exceptions.dart';
import '../state/order_flow_controller.dart';

/// What the cart can do, shared by the phone's cart screen and the web panel.
mixin CartActions<T extends StatefulWidget> on State<T> {
  bool creatingOrder = false;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _couponMessage(String code) {
    final l = AppLocalizations.of(context)!;
    switch (code) {
      case 'SIGN_IN_FOR_COUPON':
        return l.couponErrSignIn;
      case 'COUPON_NOT_FOUND':
        return l.couponErrNotFound;
      case 'COUPON_DISABLED':
        return l.couponErrDisabled;
      case 'COUPON_NOT_YET_VALID':
        return l.couponErrNotYetValid;
      case 'COUPON_EXPIRED':
        return l.couponErrExpired;
      case 'COUPON_WRONG_STORE':
        return l.couponErrWrongStore;
      case 'COUPON_USAGE_LIMIT_REACHED':
        return l.couponErrUsageLimit;
      case 'COUPON_USER_LIMIT_REACHED':
        return l.couponErrUserLimit;
      case 'COUPON_AMOUNT_EXHAUSTED':
      case 'COUPON_USER_AMOUNT_EXHAUSTED':
        return l.couponErrAmountExhausted;
      case 'COUPON_MINIMUM_ORDER_NOT_MET':
        return l.couponErrMinimumOrder;
      case 'COUPON_NOT_COMBINABLE':
        return l.couponErrNotCombinable;
      case 'COUPON_NOT_APPLICABLE':
        return l.couponErrNotApplicable;
      case 'ORDER_TOTAL_NOT_POSITIVE':
        return l.couponErrTotalNotPositive;
      default:
        return l.couponErrGeneric;
    }
  }

  Future<void> openCouponSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    final fieldFocus = FocusNode();
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 4, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.couponSheetTitle,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            // No autofocus: the keypad opens only when the customer taps the
            // field. The camera button hands focus away before opening the
            // scanner and the scanned code is applied straight away, so a
            // scan never types into the field or brings the keypad up.
            TextField(
              controller: controller,
              focusNode: fieldFocus,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: l10n.couponCodeHint,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: l10n.couponScanTooltip,
                  icon: const Icon(Icons.photo_camera_outlined),
                  onPressed: () async {
                    fieldFocus.unfocus();
                    final scanned = await Navigator.of(ctx).push<String>(
                      MaterialPageRoute(
                        builder: (_) => CameraScanScreen(
                          title: l10n.couponScanTitle,
                          showClearAll: false,
                        ),
                      ),
                    );
                    fieldFocus.unfocus();
                    if (scanned != null &&
                        scanned.trim().isNotEmpty &&
                        ctx.mounted) {
                      Navigator.of(ctx).pop(_couponFromScan(scanned));
                    }
                  },
                ),
              ),
              onSubmitted: (v) => Navigator.of(ctx).pop(v),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              child: Text(l10n.couponApply),
            ),
          ],
        ),
      ),
    );
    // Not disposed here: the sheet is still animating out and uses them.
    if (code == null || code.trim().isEmpty || !mounted) return;
    final rejected = await context.read<OrderFlowController>().applyCoupon(code);
    if (!mounted) return;
    _snack(rejected == null ? l10n.couponAppliedMessage : _couponMessage(rejected));
  }

  /// Shopping mode: the customer is already in the store, so the order is
  /// created right here in the cart — no checkout screen, no address, no
  /// shipping — and the flow goes straight to payment.
  Future<void> payInCart() async {
    if (creatingOrder) return;
    setState(() => creatingOrder = true);
    final flow = context.read<OrderFlowController>();
    final nav = Navigator.of(context);
    try {
      final order = await flow.checkout();
      if (!mounted) return;
      nav.pushNamed(Routes.invoice, arguments: order.orderId);
    } on CouponRejectedException catch (e) {
      await flow.removeCoupon();
      _snack(_couponMessage(e.code));
    } on StoreNotTakingOrdersException {
      if (mounted) _snack(AppLocalizations.of(context)!.storeNotTakingOrders);
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack(AppLocalizations.of(context)!.couponErrGeneric);
    } finally {
      if (mounted) setState(() => creatingOrder = false);
    }
  }
}

/// A coupon QR normally carries `coupon=CODE`; anything else scanned from the
/// coupon scanner is taken whole as the code.
String _couponFromScan(String raw) {
  final t = raw.trim();
  final m = RegExp(r'(?:^|[?&;\s])coupon=([^&;\s]+)', caseSensitive: false)
      .firstMatch(t);
  if (m != null) {
    final v = Uri.decodeComponent(m.group(1)!).trim();
    if (v.isNotEmpty) return v;
  }
  return t;
}
