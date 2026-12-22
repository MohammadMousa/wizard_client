import 'package:flutter/material.dart';

import '../models/category.dart';
import '../services/api_client.dart';

/// The families the design draws and tints.
enum CategoryKind { beverage, bakery, food, snack, grocery }

/// A product's color and drawing, from its category.
class CategoryStyle {
  final Color color;
  final CategoryKind kind;
  const CategoryStyle(this.color, this.kind);
}

const _kindColors = {
  CategoryKind.beverage: Color(0xFF2F7DB5),
  CategoryKind.bakery: Color(0xFFC9811A),
  CategoryKind.food: Color(0xFF8A3FA8),
  CategoryKind.snack: Color(0xFFC2455F),
  CategoryKind.grocery: Color(0xFF3E8F5A),
};

const _kindWords = {
  CategoryKind.beverage: 'bever|drink|juice|water|coffee|مشروب|عصير|قهوة|مياه',
  CategoryKind.bakery: 'baker|bread|sweet|dessert|pastr|مخبوز|خبز|حلويات|معجنات',
  CategoryKind.snack: 'snack|chips|biscuit|candy|chocolate|خفيفة|سناك|شوكولا|بسكويت',
  CategoryKind.food: 'food|meal|sandwich|kitchen|restaurant|طعام|أطعمة|وجبات',
  CategoryKind.grocery: 'grocer|market|goods|بقال|تموين',
};

/// The branch's categories, shared by the screens that draw products.
class CatalogService extends ChangeNotifier {
  List<Category> _categories = [];
  int? _storeId;
  bool _loading = false;

  List<Category> get categories => _categories;

  /// Forgets the old company's categories (marketplace switch).
  void clear() {
    _categories = [];
    _storeId = null;
    notifyListeners();
  }

  Future<void> load(ApiClient api, int storeId) async {
    if (storeId == _storeId && (_categories.isNotEmpty || _loading)) return;
    _storeId = storeId;
    _categories = [];
    _loading = true;
    try {
      final list = await api.getCategories(storeId: storeId);
      if (_storeId == storeId) _categories = list;
    } catch (_) {
      // Products still show, all drawn the same way.
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  CategoryStyle styleOf(int? categoryId) {
    final category =
        _categories.where((c) => c.id == categoryId).firstOrNull;
    final name = category?.name.values.join(' ').toLowerCase() ?? '';
    for (final e in _kindWords.entries) {
      if (name.isNotEmpty && RegExp(e.value).hasMatch(name)) {
        return CategoryStyle(_kindColors[e.key]!, e.key);
      }
    }
    // An unrecognised category keeps one color of its own.
    final kinds = CategoryKind.values;
    final kind = category == null
        ? CategoryKind.grocery
        : kinds[_categories.indexOf(category) % kinds.length];
    return CategoryStyle(_kindColors[kind]!, CategoryKind.grocery);
  }

  /// The color of a category's chip.
  /// [all] is the theme's colour for "All" (no category).
  Color colorOf(int? categoryId, Color all) =>
      categoryId == null ? all : styleOf(categoryId).color;
}

final catalogService = CatalogService();
