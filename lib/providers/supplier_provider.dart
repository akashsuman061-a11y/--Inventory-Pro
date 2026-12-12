import 'package:flutter/material.dart';
import '../models/supplier_model.dart';
import '../services/supplier_service.dart';

class SupplierProvider with ChangeNotifier {
  final SupplierService _supplierService = SupplierService();
  List<SupplierModel> _suppliers = [];
  bool _isLoading = false;
  String? _errorMessage;

  String _searchQuery = '';
  String _statusFilter = 'all';
  String _sortBy = 'name_asc';

  List<SupplierModel> get suppliers => _suppliers;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get searchQuery => _searchQuery;
  String get statusFilter => _statusFilter;
  String get sortBy => _sortBy;

  SupplierProvider() {
    loadSuppliers();
  }

  Future<void> loadSuppliers({
    String? query,
    String? statusFilter,
    String? sortBy,
  }) async {
    _isLoading = true;
    notifyListeners();

    if (query != null) _searchQuery = query;
    if (statusFilter != null) _statusFilter = statusFilter;
    if (sortBy != null) _sortBy = sortBy;

    try {
      _suppliers = await _supplierService.getAllSuppliers(
        query: _searchQuery,
        statusFilter: _statusFilter,
        sortBy: _sortBy,
      );
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    loadSuppliers();
  }

  void setStatusFilter(String status) {
    _statusFilter = status;
    loadSuppliers();
  }

  void setSortBy(String sort) {
    _sortBy = sort;
    loadSuppliers();
  }

  Future<SupplierModel?> getSupplierById(int id) async {
    try {
      return await _supplierService.getSupplierById(id);
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  Future<bool> addSupplier(SupplierModel supplier) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _supplierService.insertSupplier(supplier);
      await loadSuppliers();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateSupplier(SupplierModel supplier) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _supplierService.updateSupplier(supplier);
      if (success) await loadSuppliers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteSupplier(int id) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _supplierService.deleteSupplier(id);
      if (success) await loadSuppliers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> archiveSupplier(int id) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _supplierService.archiveSupplier(id);
      if (success) await loadSuppliers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
