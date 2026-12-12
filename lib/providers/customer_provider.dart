import 'package:flutter/material.dart';
import '../models/customer_model.dart';
import '../services/customer_service.dart';

class CustomerProvider with ChangeNotifier {
  final CustomerService _customerService = CustomerService();
  List<CustomerModel> _customers = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<CustomerModel> get customers => _customers;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  CustomerProvider() {
    loadCustomers();
  }

  Future<void> loadCustomers({String? query}) async {
    _isLoading = true;
    notifyListeners();
    try {
      _customers = await _customerService.getAllCustomers(query: query);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addCustomer(CustomerModel customer) async {
    try {
      await _customerService.insertCustomer(customer);
      await loadCustomers();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateCustomer(CustomerModel customer) async {
    try {
      final success = await _customerService.updateCustomer(customer);
      if (success) await loadCustomers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteCustomer(int id) async {
    try {
      final success = await _customerService.deleteCustomer(id);
      if (success) await loadCustomers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> collectPayment({
    required int customerId,
    required double amount,
    required String paymentMethod,
    String? reference,
    String? notes,
    required int userId,
  }) async {
    try {
      final success = await _customerService.recordPaymentCollection(
        customerId: customerId,
        amount: amount,
        paymentMethod: paymentMethod,
        reference: reference,
        notes: notes,
        userId: userId,
      );
      if (success) await loadCustomers();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
