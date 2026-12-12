import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

class AuditService {
  /// Automatically log every staff action into staff_activity_logs
  static Future<void> logActivity({
    required int staffId,
    required String staffName,
    required String activityType,
    int? relatedId,
    String resultStatus = 'success',
    String? details,
  }) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.insert('staff_activity_logs', {
        'staff_id': staffId,
        'staff_name': staffName,
        'activity_type': activityType,
        'related_id': relatedId,
        'result_status': resultStatus,
        'details': details,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Error logging staff activity: $e');
    }
  }
}
