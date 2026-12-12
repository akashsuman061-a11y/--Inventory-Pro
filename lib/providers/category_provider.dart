import 'package:flutter/material.dart';
import '../models/category_model.dart';
import '../services/category_service.dart';

class CategoryProvider with ChangeNotifier {
  final CategoryService _categoryService = CategoryService();

  List<CategoryModel> _categories = [];
  List<CategoryModel> _parentCategories = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';

  List<CategoryModel> get categories => _categories;
  List<CategoryModel> get parentCategories => _parentCategories;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  CategoryProvider() {
    loadCategories();
  }

  Future<void> loadCategories({String? query}) async {
    if (query != null) _searchQuery = query;
    _isLoading = true;
    notifyListeners();

    try {
      _categories = await _categoryService.getAllCategories(query: _searchQuery);
      _parentCategories = await _categoryService.getParentCategories();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Resolves an external category string (e.g. from online barcode APIs)
  /// to an existing category ID or automatically creates a new category.
  Future<int> resolveOrCreateCategory(String? externalCategory) async {
    if (_categories.isEmpty) {
      await loadCategories();
    }

    String cleaned = (externalCategory ?? '').trim();
    if (cleaned.contains(':')) {
      cleaned = cleaned.split(':').last.trim();
    }
    cleaned = cleaned.replaceAll('-', ' ').replaceAll('_', ' ').trim();

    if (cleaned.isEmpty || cleaned.toLowerCase() == 'general' || cleaned.toLowerCase() == 'product') {
      final gen = _categories.where((c) => c.name.toLowerCase() == 'general' || c.name.toLowerCase() == 'grocery').firstOrNull;
      if (gen != null && gen.id != null) return gen.id!;
      if (_categories.isNotEmpty && _categories.first.id != null) return _categories.first.id!;
    }

    final normalized = cleaned.toLowerCase();

    // 1. Exact match
    final exactMatch = _categories.where((c) => c.name.trim().toLowerCase() == normalized).firstOrNull;
    if (exactMatch != null && exactMatch.id != null) {
      return exactMatch.id!;
    }

    // 2. Synonym match
    final targetCatName = _mapSynonymCategoryName(normalized);
    final synonymMatch = _categories.where((c) => c.name.trim().toLowerCase() == targetCatName.toLowerCase()).firstOrNull;
    if (synonymMatch != null && synonymMatch.id != null) {
      return synonymMatch.id!;
    }

    // 3. Substring match
    final substringMatch = _categories.where((c) =>
    c.name.toLowerCase().contains(normalized) || normalized.contains(c.name.toLowerCase())
    ).firstOrNull;
    if (substringMatch != null && substringMatch.id != null) {
      return substringMatch.id!;
    }

    // 4. Auto-create new category if no match exists!
    final formattedName = _capitalizeWords(targetCatName.isNotEmpty ? targetCatName : cleaned);
    final now = DateTime.now().toIso8601String();
    final newCat = CategoryModel(
      name: formattedName,
      description: 'Auto-created category from scanned item ($cleaned)',
      iconName: _getCategoryIconName(formattedName),
      imagePath: getCategorySampleImage(formattedName),
      createdAt: now,
      updatedAt: now,
    );

    try {
      final newId = await _categoryService.insertCategory(newCat);
      await loadCategories();
      return newId;
    } catch (e) {
      await loadCategories();
      final retryMatch = _categories.where((c) => c.name.toLowerCase() == formattedName.toLowerCase()).firstOrNull;
      if (retryMatch != null && retryMatch.id != null) return retryMatch.id!;
      return _categories.isNotEmpty && _categories.first.id != null ? _categories.first.id! : 1;
    }
  }

  static String getCategorySampleImage(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('grocer') || lower.contains('food')) {
      return 'https://images.unsplash.com/photo-1542838132-92c53300491e?w=400&auto=format&fit=crop';
    }
    if (lower.contains('beverage') || lower.contains('drink') || lower.contains('juice') || lower.contains('soda')) {
      return 'https://images.unsplash.com/photo-1527661591475-527312dd65f5?w=400&auto=format&fit=crop';
    }
    if (lower.contains('dairy') || lower.contains('milk') || lower.contains('cheese') || lower.contains('bakery')) {
      return 'https://images.unsplash.com/photo-1628088062854-d1870b4553da?w=400&auto=format&fit=crop';
    }
    if (lower.contains('snack') || lower.contains('sweet') || lower.contains('biscuit') || lower.contains('chocolate')) {
      return 'https://images.unsplash.com/photo-1599490659213-e2b9527bd087?w=400&auto=format&fit=crop';
    }
    if (lower.contains('beauty') || lower.contains('care') || lower.contains('cosmetic') || lower.contains('soap')) {
      return 'https://images.unsplash.com/photo-1522337360788-8b13dee7a37e?w=400&auto=format&fit=crop';
    }
    if (lower.contains('electronic') || lower.contains('phone') || lower.contains('gadget') || lower.contains('device')) {
      return 'https://images.unsplash.com/photo-1498049794561-7780e7231661?w=400&auto=format&fit=crop';
    }
    if (lower.contains('cloth') || lower.contains('apparel') || lower.contains('wear')) {
      return 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=400&auto=format&fit=crop';
    }
    if (lower.contains('house') || lower.contains('clean') || lower.contains('utility')) {
      return 'https://images.unsplash.com/photo-1583947215259-38e31be8751f?w=400&auto=format&fit=crop';
    }
    if (lower.contains('fruit') || lower.contains('veg')) {
      return 'https://images.unsplash.com/photo-1610832958506-aa56368176cf?w=400&auto=format&fit=crop';
    }
    if (lower.contains('stationery') || lower.contains('book')) {
      return 'https://images.unsplash.com/photo-1456513080510-7bf3a84b82f8?w=400&auto=format&fit=crop';
    }
    return 'https://images.unsplash.com/photo-1607082348824-0a96f2a4b9da?w=400&auto=format&fit=crop';
  }

  static String _mapSynonymCategoryName(String raw) {
    if (raw.contains('food') || raw.contains('snack') || raw.contains('biscuit') || raw.contains('chips') || raw.contains('chocolate') || raw.contains('candy') || raw.contains('sweet')) {
      return 'Snacks & Foods';
    }
    if (raw.contains('beverage') || raw.contains('drink') || raw.contains('juice') || raw.contains('soda') || raw.contains('tea') || raw.contains('coffee') || raw.contains('water')) {
      return 'Beverages & Drinks';
    }
    if (raw.contains('dairy') || raw.contains('milk') || raw.contains('cheese') || raw.contains('butter') || raw.contains('curd') || raw.contains('yogurt') || raw.contains('bakery')) {
      return 'Dairy & Bakery';
    }
    if (raw.contains('beauty') || raw.contains('soap') || raw.contains('shampoo') || raw.contains('cosmetic') || raw.contains('hygiene') || raw.contains('lotion') || raw.contains('personal care')) {
      return 'Beauty & Personal Care';
    }
    if (raw.contains('electronic') || raw.contains('phone') || raw.contains('cable') || raw.contains('gadget') || raw.contains('charger') || raw.contains('device')) {
      return 'Electronics';
    }
    if (raw.contains('grocer') || raw.contains('grain') || raw.contains('rice') || raw.contains('oil') || raw.contains('flour') || raw.contains('spice') || raw.contains('pulse')) {
      return 'Groceries';
    }
    if (raw.contains('cloth') || raw.contains('apparel') || raw.contains('shirt') || raw.contains('pant') || raw.contains('wear')) {
      return 'Clothing & Apparel';
    }
    if (raw.contains('stationery') || raw.contains('book') || raw.contains('pen') || raw.contains('paper') || raw.contains('office')) {
      return 'Stationery';
    }
    return raw;
  }

  static String _capitalizeWords(String input) {
    if (input.isEmpty) return 'General';
    return input.split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }

  static String _getCategoryIconName(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('beverage') || lower.contains('drink')) return 'local_drink';
    if (lower.contains('food') || lower.contains('snack')) return 'fastfood';
    if (lower.contains('dairy')) return 'bakery_dining';
    if (lower.contains('beauty') || lower.contains('care')) return 'spa';
    if (lower.contains('electronic')) return 'devices';
    if (lower.contains('grocer')) return 'shopping_cart';
    if (lower.contains('cloth')) return 'checkroom';
    return 'category';
  }

  Future<bool> addCategory(CategoryModel category) async {
    try {
      await _categoryService.insertCategory(category);
      await loadCategories();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateCategory(CategoryModel category) async {
    try {
      final success = await _categoryService.updateCategory(category);
      if (success) await loadCategories();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteCategory(int id) async {
    try {
      final success = await _categoryService.deleteCategory(id);
      if (success) await loadCategories();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
