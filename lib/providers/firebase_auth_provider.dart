import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' as auth;
import '../services/cloud_sync_service.dart';
import '../services/firebase_auth_service.dart';

class FirebaseAuthProvider with ChangeNotifier {
  final FirebaseAuthService _authService = FirebaseAuthService();
  final CloudSyncService _syncService = CloudSyncService();

  auth.User? _firebaseUser;
  UserProfile? _userProfile;
  bool _isLoading = false;
  String? _errorMessage;

  auth.User? get firebaseUser => _firebaseUser;
  UserProfile? get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _firebaseUser != null;

  bool get isAdmin => _userProfile?.role == 'Admin';
  bool get isManager => _userProfile?.role == 'Manager' || isAdmin;
  bool get isStaff => _userProfile != null;

  FirebaseAuthProvider() {
    _initAuthListener();
  }

  void _initAuthListener() {
    auth.FirebaseAuth.instance.authStateChanges().listen((user) async {
      _firebaseUser = user;
      if (user != null) {
        _userProfile = await _authService.getUserProfile(user.uid);
        await _syncService.autoRestoreIfEmpty(user.uid);
      } else {
        _userProfile = null;
      }
      notifyListeners();
    });
  }

  Future<bool> signIn(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final credential = await _authService.signIn(email: email, password: password);
      _firebaseUser = credential.user;
      if (_firebaseUser != null) {
        _userProfile = await _authService.getUserProfile(_firebaseUser!.uid);
        await _syncService.autoRestoreIfEmpty(_firebaseUser!.uid);
      }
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

  Future<bool> signUp({required String email, required String password, required String fullName, String role = 'Staff'}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final credential = await _authService.signUp(email: email, password: password, fullName: fullName, role: role);
      _firebaseUser = credential.user;
      if (_firebaseUser != null) {
        _userProfile = await _authService.getUserProfile(_firebaseUser!.uid);
      }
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

  Future<bool> sendPasswordResetEmail(String email) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _authService.sendPasswordResetEmail(email: email);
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

  Future<void> signOut() async {
    await _authService.signOut();
    _firebaseUser = null;
    _userProfile = null;
    notifyListeners();
  }

  Future<bool> updateProfile(UserProfile profile) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _authService.updateUserProfile(profile);
      _userProfile = profile;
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
}
