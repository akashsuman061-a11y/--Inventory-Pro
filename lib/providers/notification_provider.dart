import 'package:flutter/material.dart';
import '../services/notification_service.dart';

class NotificationProvider with ChangeNotifier {
  final NotificationService _service = NotificationService();
  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;
  bool _isLoading = false;

  List<NotificationModel> get notifications => _notifications;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;

  NotificationProvider() {
    Future.microtask(() => refresh());
  }

  Future<void> refresh({int userId = 1}) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _service.scanAllProductsAndNotify();
      _notifications = await _service.getNotifications(userId: userId);
      _unreadCount = await _service.getUnreadCount(userId: userId);
    } catch (e) {
      debugPrint('Error refreshing notification provider: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> markAsRead(int id, {int userId = 1}) async {
    await _service.markAsRead(id);
    _notifications = await _service.getNotifications(userId: userId);
    _unreadCount = await _service.getUnreadCount(userId: userId);
    notifyListeners();
  }

  Future<void> markAllAsRead({int userId = 1}) async {
    await _service.markAllAsRead(userId: userId);
    _notifications = await _service.getNotifications(userId: userId);
    _unreadCount = 0;
    notifyListeners();
  }

  Future<void> clearAll({int userId = 1}) async {
    await _service.clearAll(userId: userId);
    _notifications = [];
    _unreadCount = 0;
    notifyListeners();
  }
}
