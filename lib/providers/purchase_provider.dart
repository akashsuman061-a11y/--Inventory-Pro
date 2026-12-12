import 'package:flutter/material.dart';
import '../models/purchase_model.dart';
import '../services/purchase_service.dart';

class PurchaseProvider with ChangeNotifier {
  final PurchaseService _purchaseService = PurchaseService();
  List<PurchaseModel> _purchases = [];
  bool _isLoading = false;
  String? _errorMessage;

  String _searchQuery = '';
  String _statusFilter = 'All';
  String? _startDate;
  String? _endDate;
  int? _supplierId;

  List<PurchaseModel> get purchases => _purchases;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get searchQuery => _searchQuery;
  String get statusFilter => _statusFilter;
  String? get startDate => _startDate;
  String? get endDate => _endDate;
  int? get supplierId => _supplierId;

  PurchaseProvider() {
    loadPurchases();
  }

  Future<void> loadPurchases({
    String? query,
    String? statusFilter,
    String? startDate,
    String? endDate,
    int? supplierId,
  }) async {
    _isLoading = true;
    notifyListeners();

    if (query != null) _searchQuery = query;
    if (statusFilter != null) _statusFilter = statusFilter;
    if (startDate != null) _startDate = startDate;
    if (endDate != null) _endDate = endDate;
    if (supplierId != null) _supplierId = supplierId;

    try {
      _purchases = await _purchaseService.getAllPurchases(
        query: _searchQuery,
        statusFilter: _statusFilter,
        startDate: _startDate,
        endDate: _endDate,
        supplierId: _supplierId,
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
    loadPurchases();
  }

  void setStatusFilter(String status) {
    _statusFilter = status;
    loadPurchases();
  }

  void setDateRange(String? start, String? end) {
    _startDate = start;
    _endDate = end;
    loadPurchases();
  }

  void setSupplierFilter(int? suppId) {
    _supplierId = suppId;
    loadPurchases();
  }

  Future<PurchaseModel?> getPurchaseById(int id) async {
    try {
      return await _purchaseService.getPurchaseById(id);
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  Future<String> generateNextInvoiceNumber() async {
    return await _purchaseService.generateNextInvoiceNumber();
  }

  Future<String> generateNextPurchaseNumber() async {
    return await _purchaseService.generateNextPurchaseNumber();
  }

  Future<bool> createPurchase(PurchaseModel purchase, List<PurchaseItemModel> items) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _purchaseService.createPurchase(purchase, items);
      await loadPurchases();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> receivePurchaseItems({
    required int purchaseId,
    required Map<int, double> itemReceivedQtyMap,
    required int userId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _purchaseService.receivePurchaseItems(
        purchaseId: purchaseId,
        itemReceivedQtyMap: itemReceivedQtyMap,
        userId: userId,
      );
      if (success) await loadPurchases();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> cancelPurchase(int purchaseId, int userId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _purchaseService.cancelPurchase(purchaseId, userId);
      if (success) await loadPurchases();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  String exportToCsv() {
    final buffer = StringBuffer();
    buffer.writeln('PO Number,Invoice Number,Supplier,Date,Status,Total Amount,Paid Amount,Due Amount');
    for (var p in _purchases) {
      buffer.writeln('"${p.purchaseNumber}","${p.supplierInvoiceNumber ?? p.invoiceNumber}","${p.supplierName ?? ""}","${p.purchaseDate}","${p.purchaseStatus}",${p.grandTotal},${p.paidAmount},${p.dueAmount}');
    }
    return buffer.toString();
  }
}
