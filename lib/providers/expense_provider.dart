import 'package:flutter/material.dart';
import '../models/expense_model.dart';
import '../services/expense_service.dart';

class ExpenseProvider with ChangeNotifier {
  final ExpenseService _expenseService = ExpenseService();
  List<ExpenseModel> _expenses = [];
  List<ExpenseCategoryModel> _categories = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<ExpenseModel> get expenses => _expenses;
  List<ExpenseCategoryModel> get categories => _categories;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  ExpenseProvider() {
    loadData();
  }

  Future<void> loadData({int? categoryId, String? startDate, String? endDate}) async {
    _isLoading = true;
    notifyListeners();
    try {
      _categories = await _expenseService.getExpenseCategories();
      _expenses = await _expenseService.getAllExpenses(
        categoryId: categoryId,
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

  Future<bool> addExpense(ExpenseModel expense) async {
    try {
      await _expenseService.insertExpense(expense);
      await loadData();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateExpense(ExpenseModel expense) async {
    try {
      final success = await _expenseService.updateExpense(expense);
      if (success) await loadData();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteExpense(int id) async {
    try {
      final success = await _expenseService.deleteExpense(id);
      if (success) await loadData();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> addExpenseCategory(String name, String? description) async {
    try {
      final cat = ExpenseCategoryModel(
        name: name,
        description: description,
        createdAt: DateTime.now().toIso8601String(),
      );
      await _expenseService.insertExpenseCategory(cat);
      await loadData();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
