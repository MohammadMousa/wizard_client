import '../models/order.dart';
import '../state/order_flow_controller.dart';

/// Puts an earlier order's pieces back in the cart. Weighed lines are left out
/// (they cannot be ordered online); today's prices come from the new quote.
int addOrderToCart(OrderFlowController flow, WizardOrder order) {
  var added = 0;
  for (final line in order.items) {
    final qty = line.quantity;
    if (qty != qty.roundToDouble() || qty <= 0) continue;
    flow.addLine(line.productId, line.name, qty.toInt());
    added++;
  }
  return added;
}
