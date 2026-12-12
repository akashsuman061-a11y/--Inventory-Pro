class StaffActivityModel {
  final int? id;
  final int staffId;
  final String? staffName;
  final String activityType; // 'login', 'logout', 'product_added', 'product_edited', 'barcode_scanned', 'sale_created', 'arrival_confirmed', 'damage_reported'
  final int? relatedId;
  final String resultStatus; // 'success', 'failed', 'pending'
  final String? details;
  final String createdAt;

  StaffActivityModel({
    this.id,
    required this.staffId,
    this.staffName,
    required this.activityType,
    this.relatedId,
    this.resultStatus = 'success',
    this.details,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'staff_id': staffId,
      'staff_name': staffName,
      'activity_type': activityType,
      'related_id': relatedId,
      'result_status': resultStatus,
      'details': details,
      'created_at': createdAt,
    };
  }

  factory StaffActivityModel.fromMap(Map<String, dynamic> map) {
    return StaffActivityModel(
      id: map['id'] as int?,
      staffId: map['staff_id'] as int? ?? 1,
      staffName: map['staff_name'] as String?,
      activityType: map['activity_type'] as String? ?? 'general',
      relatedId: map['related_id'] as int?,
      resultStatus: map['result_status'] as String? ?? 'success',
      details: map['details'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
