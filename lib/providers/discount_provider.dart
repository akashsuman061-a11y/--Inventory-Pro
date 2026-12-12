import 'package:flutter/material.dart';
import '../models/discount_model.dart';
import '../services/discount_service.dart';

class DiscountProvider with ChangeNotifier {
  final DiscountService _discountService = DiscountService();
  List<DiscountModel> _discounts = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<DiscountModel> get discounts => _discounts;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  DiscountProvider() {
    loadDiscounts();
  }

  Future<void> loadDiscounts() async {
    _isLoading = true;
    notifyListeners();
    try {
      _discounts = await _discountService.getAllDiscounts();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addDiscount(DiscountModel discount) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _discountService.insertDiscount(discount);
      await loadDiscounts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> editDiscount(DiscountModel discount) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _discountService.updateDiscount(discount);
      await loadDiscounts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeDiscount(int id) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _discountService.deleteDiscount(id);
      await loadDiscounts();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
