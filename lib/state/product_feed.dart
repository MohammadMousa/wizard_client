import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/api_client.dart';
import '../services/api_exceptions.dart';

/// One catalog query: a branch's products by category or by search text,
/// page after page.
class ProductFeed extends ChangeNotifier {
  final ApiClient api;
  final int pageSize;
  ProductFeed(this.api, {this.pageSize = 24, int? categoryId, String? query})
      : _categoryId = categoryId,
        _query = query ?? '';

  final List<Product> products = [];
  int? _storeId;
  int? _categoryId;
  String _query;
  int _page = 0;
  bool hasMore = false;
  bool loading = false;

  /// The server's message, or empty when the server could not be reached.
  String? error;

  // Bumped on every new query so a slow older reply cannot overwrite a newer one.
  int _generation = 0;
  bool _disposed = false;

  int? get storeId => _storeId;
  int? get categoryId => _categoryId;
  String get query => _query;

  void setStore(int id) {
    if (id == _storeId) return;
    // Another branch has its own categories.
    if (_storeId != null) _categoryId = null;
    _storeId = id;
    reload();
  }

  void pickCategory(int? id) {
    _categoryId = id;
    _query = '';
    reload();
  }

  void search(String text) {
    _query = text.trim();
    reload();
  }

  Future<void> reload() {
    _generation++;
    products.clear();
    _page = 0;
    hasMore = false;
    error = null;
    loading = false;
    return _load(_generation);
  }

  Future<void> loadMore() async {
    if (loading || !hasMore) return;
    await _load(_generation);
  }

  Future<void> _load(int generation) async {
    final store = _storeId;
    if (store == null) {
      _changed();
      return;
    }
    loading = true;
    _changed();
    try {
      final result = _query.isNotEmpty
          ? await api.searchProducts(
              q: _query, storeId: store, page: _page, size: pageSize)
          : await api.getProducts(
              storeId: store,
              page: _page,
              size: pageSize,
              categoryId: _categoryId);
      if (generation != _generation) return;
      products.addAll(result.products);
      hasMore = result.hasMore;
      _page++;
    } catch (e) {
      if (generation != _generation) return;
      error = e is ApiException ? e.message : '';
    }
    loading = false;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
