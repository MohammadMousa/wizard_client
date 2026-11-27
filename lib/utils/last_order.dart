import '../models/order.dart';
import '../services/api_client.dart';

/// The customer's latest order at a branch, with its lines (the history carries
/// none). Null when there is none or it cannot be read: it is an extra.
Future<WizardOrder?> fetchLastOrder(
    ApiClient api, String token, int storeId) async {
  try {
    final list = await api.getOrderHistory(token, storeId: storeId, size: 1);
    if (list.isEmpty) return null;
    final order = await api.getOrder(list.first.orderId);
    return order.items.isEmpty ? null : order;
  } catch (_) {
    return null;
  }
}
