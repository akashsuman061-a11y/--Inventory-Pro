import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();

  UserModel? _currentUser = UserModel(
    id: 1,
    name: 'AKASH SUMAN',
    email: 'admin@stockmaster.com',
    roleId: 1,
    roleName: 'Admin',
    phone: '1234567890',
    status: 'active',
    createdAt: DateTime.now().toIso8601String(),
    updatedAt: DateTime.now().toIso8601String(),
  );

  bool _isLoading = false;
  String? _errorMessage;

  UserModel? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool get isAdmin => _currentUser?.roleId == 1 || _currentUser?.roleName == 'Admin';
  bool get isManager => _currentUser?.roleId == 2 || _currentUser?.roleName == 'Manager' || isAdmin;
  bool get isStaff => _currentUser != null;

  AuthProvider() {
    _checkAutoLogin();
  }

  Future<void> _checkAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userEmail = prefs.getString('logged_user_email');
      if (userEmail != null && userEmail.isNotEmpty) {
        final users = await _authService.getAllUsers();
        if (users.isNotEmpty) {
          _currentUser = users.firstWhere(
            (u) => u.email.toLowerCase() == userEmail.toLowerCase(),
            orElse: () => users.first,
          );
        }
      } else {
        _currentUser = null;
      }
    } catch (e) {
      debugPrint('Auto login check: $e');
      _currentUser = null;
    } finally {
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = await _authService.login(email, password);
      if (user != null) {
        _currentUser = user;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('logged_user_email', user.email);
        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        _errorMessage = 'Invalid email address or password.';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> registerUser({
    required String name,
    required String email,
    required String password,
    required int roleId,
    String? phone,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = await _authService.registerUser(
        name: name,
        email: email,
        password: password,
        roleId: roleId,
        phone: phone,
      );

      _currentUser = user;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('logged_user_email', user.email);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_user_email');
    _currentUser = null;
    notifyListeners();
  }

  Future<bool> changePassword(String oldPassword, String newPassword) async {
    if (_currentUser == null) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final success = await _authService.changePassword(_currentUser!.id!, oldPassword, newPassword);
      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateProfile(String name, String email, String? phone) async {
    if (_currentUser == null) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final success = await _authService.updateProfile(_currentUser!.id!, name, email, phone);
      if (success) {
        _currentUser = UserModel(
          id: _currentUser!.id,
          name: name,
          email: email,
          roleId: _currentUser!.roleId,
          roleName: _currentUser!.roleName,
          phone: phone,
          status: _currentUser!.status,
          createdAt: _currentUser!.createdAt,
          updatedAt: DateTime.now().toIso8601String(),
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('logged_user_email', email);
      }
      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
