import 'package:flutter/material.dart';
import '../models/product_model.dart';
import '../services/csv_service.dart';
import '../services/product_service.dart';
import '../services/cloud_sync_service.dart';

class ProductProvider with ChangeNotifier {
  final ProductService _productService = ProductService();
  final CsvService _csvService = CsvService();

  List<ProductModel> _products = [];
  List<String> _brandsList = [];
  final Set<int> _selectedProductIds = {};

  bool _isLoading = false;
  String? _errorMessage;

  String _searchQuery = '';
  int? _selectedCategoryId;
  int? _selectedSubcategoryId;
  String _selectedBrand = 'All Brands';
  String _stockFilter = 'all';
  String _statusFilter = 'all';
  String _sortBy = 'name';

  List<ProductModel> get products => _products;
  List<String> get brandsList => _brandsList;
  Set<int> get selectedProductIds => _selectedProductIds;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get searchQuery => _searchQuery;
  int? get selectedCategoryId => _selectedCategoryId;
  int? get selectedSubcategoryId => _selectedSubcategoryId;
  String get selectedBrand => _selectedBrand;
  String get stockFilter => _stockFilter;
  String get statusFilter => _statusFilter;
  String get sortBy => _sortBy;

  ProductProvider() {
    loadProducts();
  }

  Future<void> loadProducts() async {
    _isLoading = true;
    notifyListeners();

    try {
      _products = await _productService.getAllProducts(
        searchQuery: _searchQuery,
        categoryId: _selectedCategoryId,
        subcategoryId: _selectedSubcategoryId,
        brand: _selectedBrand,
        stockFilter: _stockFilter == 'all' ? null : _stockFilter,
        statusFilter: _statusFilter,
        sortBy: _sortBy,
      );
      _brandsList = await _productService.getAllBrands();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void toggleProductSelection(int productId) {
    if (_selectedProductIds.contains(productId)) {
      _selectedProductIds.remove(productId);
    } else {
      _selectedProductIds.add(productId);
    }
    notifyListeners();
  }

  void toggleSelectAllProducts() {
    if (_selectedProductIds.length == _products.length) {
      _selectedProductIds.clear();
    } else {
      _selectedProductIds.clear();
      for (var p in _products) {
        if (p.id != null) _selectedProductIds.add(p.id!);
      }
    }
    notifyListeners();
  }

  void clearSelection() {
    _selectedProductIds.clear();
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    loadProducts();
  }

  void setCategoryFilter(int? categoryId) {
    _selectedCategoryId = categoryId;
    _selectedSubcategoryId = null;
    loadProducts();
  }

  void setSubcategoryFilter(int? subcategoryId) {
    _selectedSubcategoryId = subcategoryId;
    loadProducts();
  }

  void setBrandFilter(String brand) {
    _selectedBrand = brand;
    loadProducts();
  }

  void setStockFilter(String filter) {
    _stockFilter = filter;
    loadProducts();
  }

  void setStatusFilter(String filter) {
    _statusFilter = filter;
    loadProducts();
  }

  void setSortBy(String sort) {
    _sortBy = sort;
    loadProducts();
  }

  Future<bool> addProduct(ProductModel product) async {
    try {
      await _productService.insertProduct(product);
      await loadProducts();
      CloudSyncService().autoBackupIfLoggedIn();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateProduct(ProductModel product) async {
    try {
      final success = await _productService.updateProduct(product);
      if (success) {
        await loadProducts();
        CloudSyncService().autoBackupIfLoggedIn();
      }
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteProduct(int id) async {
    try {
      final success = await _productService.deleteProduct(id);
      if (success) await loadProducts();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> bulkAssignCategory(int categoryId) async {
    try {
      await _productService.bulkAssignCategory(_selectedProductIds.toList(), categoryId);
      clearSelection();
      await loadProducts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> bulkUpdateStatus(String status) async {
    try {
      await _productService.bulkUpdateStatus(_selectedProductIds.toList(), status);
      clearSelection();
      await loadProducts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> bulkUpdateGst(double gstRate) async {
    try {
      await _productService.bulkUpdateGst(_selectedProductIds.toList(), gstRate);
      clearSelection();
      await loadProducts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> bulkDelete() async {
    try {
      await _productService.bulkDelete(_selectedProductIds.toList());
      clearSelection();
      await loadProducts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  String exportToCsv() {
    return _csvService.exportProductsToCsv(_products);
  }

  Future<CsvImportResult> validateCsvImport(String csvContent) async {
    return await _csvService.parseAndValidateProductCsv(csvContent);
  }

  Future<bool> importValidProducts(List<ProductModel> validProducts) async {
    try {
      await _productService.importProductsList(validProducts);
      await loadProducts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<ProductModel?> getProductByBarcode(String barcode) async {
    final cleanCode = barcode.trim();
    if (cleanCode.isEmpty) return null;

    // 1. Direct exact lookup in SQLite
    final directMatch = await _productService.getProductByBarcode(cleanCode);
    if (directMatch != null) return directMatch;

    // 2. Leading zero variants (UPC-A 12-digit <-> EAN-13 13-digit)
    if (cleanCode.length == 12 && RegExp(r'^\d{12}$').hasMatch(cleanCode)) {
      final withLeadingZero = await _productService.getProductByBarcode('0$cleanCode');
      if (withLeadingZero != null) return withLeadingZero;
    } else if (cleanCode.length == 13 && cleanCode.startsWith('0')) {
      final withoutLeadingZero = await _productService.getProductByBarcode(cleanCode.substring(1));
      if (withoutLeadingZero != null) return withoutLeadingZero;
    }

    // 3. Fallback: Match against loaded products by barcode or SKU
    final lowerCode = cleanCode.toLowerCase();
    for (final p in _products) {
      final pBarcode = (p.barcode ?? '').trim().toLowerCase();
      final pSku = p.sku.trim().toLowerCase();
      if (pBarcode == lowerCode || pSku == lowerCode) {
        return p;
      }
    }

    return null;
  }

  Future<ProductModel?> getProductDetails(int id) async {
    return await _productService.getProductById(id);
  }
}