import 'package:flutter/material.dart';
import '../services/settings_service.dart';
import '../core/constants/app_constants.dart';

class SettingsProvider with ChangeNotifier {
  final SettingsService _settingsService = SettingsService();

  Map<String, String> _settings = {};
  bool _isLoading = false;
  String? _errorMessage;

  Map<String, String> get settings => _settings;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get businessName => _settings[AppConstants.keyBusinessName] ?? 'Stockly Store';
  String get businessEmail => _settings[AppConstants.keyBusinessEmail] ?? 'contact@stockly.com';
  String get businessPhone => _settings[AppConstants.keyBusinessPhone] ?? '+91 9876543210';
  String get businessAddress => _settings[AppConstants.keyBusinessAddress] ?? 'Main Store Location';
  String get businessGst => _settings[AppConstants.keyBusinessGst] ?? '';
  String get currencySymbol => _settings[AppConstants.keyCurrency] ?? '₹';
  bool get shakeToFlashlight => (_settings[AppConstants.keyShakeToFlashlight] ?? 'false') == 'true';

  SettingsProvider() {
    loadSettings();
  }

  Future<void> loadSettings() async {
    _isLoading = true;
    notifyListeners();
    try {
      _settings = await _settingsService.getAllSettings();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> updateBusinessInfo({
    required String name,
    required String email,
    required String phone,
    required String address,
    required String gst,
    required String currency,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _settingsService.updateBusinessInfo(
        name: name,
        email: email,
        phone: phone,
        address: address,
        gst: gst,
        currency: currency,
      );
      await loadSettings();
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

  Future<bool> updateShakeToFlashlight(bool enabled) async {
    try {
      await _settingsService.updateSetting(AppConstants.keyShakeToFlashlight, enabled.toString());
      await loadSettings();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> backupDatabase(String destPath) async {
    try {
      await _settingsService.backupDatabase(destPath);
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetApplication() async {
    _isLoading = true;
    notifyListeners();
    try {
      final success = await _settingsService.resetApplication();
      if (success) await loadSettings();
      return success;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
