import 'package:flutter/material.dart';
import '../models/stock_transaction_model.dart';
import '../services/stock_service.dart';

class InventoryProvider with ChangeNotifier {
  final StockService _stockService = StockService();

  List<StockTransactionModel> _transactions = [];
  List<LowStockReorderItem> _reorderSuggestions = [];

  bool _isLoading = false;
  String? _errorMessage;

  List<StockTransactionModel> get transactions => _transactions;
  List<LowStockReorderItem> get reorderSuggestions => _reorderSuggestions;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  InventoryProvider() {
    loadTransactions();
    loadReorderSuggestions();
  }

  Future<void> loadTransactions({
    int? productId,
    String? typeFilter,
    String? startDate,
    String? endDate,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      _transactions = await _stockService.getStockTransactions(
        productId: productId,
        typeFilter: typeFilter,
        startDate: startDate,
        endDate: endDate,
      );
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadReorderSuggestions() async {
    try {
      _reorderSuggestions = await _stockService.getLowStockReorderSuggestions();
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    }
  }

  Future<bool> addStockIn({
    required int productId,
    int? batchId,
    String? batchNumber,
    String? manufacturingDate,
    String? expiryDate,
    required double quantity,
    double? purchaseCost,
    int? supplierId,
    String reason = 'Manual Receiving',
    String? notes,
    required int userId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _stockService.addStockIn(
        productId: productId,
        batchId: batchId,
        batchNumber: batchNumber,
        manufacturingDate: manufacturingDate,
        expiryDate: expiryDate,
        quantity: quantity,
        purchaseCost: purchaseCost,
        supplierId: supplierId,
        reason: reason,
        notes: notes,
        userId: userId,
      );
      if (success) {
        await loadTransactions();
        await loadReorderSuggestions();
      }
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> addStockOut({
    required int productId,
    int? batchId,
    required double quantity,
    required String reason,
    String? notes,
    required int userId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _stockService.addStockOut(
        productId: productId,
        batchId: batchId,
        quantity: quantity,
        reason: reason,
        notes: notes,
        userId: userId,
      );
      if (success) {
        await loadTransactions();
        await loadReorderSuggestions();
      }
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> addStockAdjustment({
    required int productId,
    int? batchId,
    required double adjustedQuantity,
    required String reason,
    String? notes,
    required int userId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final success = await _stockService.addStockAdjustment(
        productId: productId,
        batchId: batchId,
        adjustedQuantity: adjustedQuantity,
        reason: reason,
        notes: notes,
        userId: userId,
      );
      if (success) {
        await loadTransactions();
        await loadReorderSuggestions();
      }
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> addAdjustment({
    required int productId,
    required String type,
    required double quantity,
    String? notes,
    required int userId,
  }) async {
    if (type == 'Stock In' || type == 'Returned') {
      return await addStockIn(
        productId: productId,
        quantity: quantity,
        reason: type,
        notes: notes,
        userId: userId,
      );
    } else {
      return await addStockOut(
        productId: productId,
        quantity: quantity,
        reason: type,
        notes: notes,
        userId: userId,
      );
    }
  }
}
