class DiscountModel {
  final int? id;
  final String name;
  final String discountType; // 'Percentage', 'Fixed', 'Product', 'Category', 'Customer', 'Promotional'
  final double discountValue;
  final String? startDate;
  final String? endDate;
  final double minPurchaseAmount;
  final double? maxDiscountLimit;
  final String? applicableProducts; // comma separated IDs or JSON
  final String? applicableCategories; // comma separated IDs
  final String? applicableCustomers; // comma separated IDs
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  DiscountModel({
    this.id,
    required this.name,
    required this.discountType,
    required this.discountValue,
    this.startDate,
    this.endDate,
    this.minPurchaseAmount = 0.0,
    this.maxDiscountLimit,
    this.applicableProducts,
    this.applicableCategories,
    this.applicableCustomers,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'discount_type': discountType,
      'discount_value': discountValue,
      'start_date': startDate,
      'end_date': endDate,
      'min_purchase_amount': minPurchaseAmount,
      'max_discount_limit': maxDiscountLimit,
      'applicable_products': applicableProducts,
      'applicable_categories': applicableCategories,
      'applicable_customers': applicableCustomers,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory DiscountModel.fromMap(Map<String, dynamic> map) {
    return DiscountModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      discountType: map['discount_type'] as String? ?? 'Percentage',
      discountValue: (map['discount_value'] as num? ?? 0.0).toDouble(),
      startDate: map['start_date'] as String?,
      endDate: map['end_date'] as String?,
      minPurchaseAmount: (map['min_purchase_amount'] as num? ?? 0.0).toDouble(),
      maxDiscountLimit: (map['max_discount_limit'] as num?)?.toDouble(),
      applicableProducts: map['applicable_products'] as String?,
      applicableCategories: map['applicable_categories'] as String?,
      applicableCustomers: map['applicable_customers'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }

  bool isCurrentlyValid() {
    if (!isActive) return false;
    final now = DateTime.now();
    if (startDate != null && startDate!.isNotEmpty) {
      final start = DateTime.tryParse(startDate!);
      if (start != null && now.isBefore(start)) return false;
    }
    if (endDate != null && endDate!.isNotEmpty) {
      final end = DateTime.tryParse(endDate!);
      if (end != null && now.isAfter(end)) return false;
    }
    return true;
  }
}
