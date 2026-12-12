class BatchModel {
  final int? id;
  final int productId;
  final String batchNumber;
  final String? manufacturingDate;
  final String? expiryDate;
  final double purchasePrice;
  final double wholesalePrice;
  final double retailPrice;
  final double availableQuantity;
  final String status;
  final String createdAt;
  final String updatedAt;

  BatchModel({
    this.id,
    required this.productId,
    required this.batchNumber,
    this.manufacturingDate,
    this.expiryDate,
    required this.purchasePrice,
    required this.wholesalePrice,
    required this.retailPrice,
    required this.availableQuantity,
    this.status = 'active',
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isExpired {
    if (expiryDate == null || expiryDate!.isEmpty) return false;
    final exp = DateTime.tryParse(expiryDate!);
    if (exp == null) return false;
    return exp.isBefore(DateTime.now());
  }

  bool get isNearExpiry {
    if (expiryDate == null || expiryDate!.isEmpty) return false;
    final exp = DateTime.tryParse(expiryDate!);
    if (exp == null) return false;
    final daysLeft = exp.difference(DateTime.now()).inDays;
    return daysLeft >= 0 && daysLeft <= 30;
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'batch_number': batchNumber,
      'manufacturing_date': manufacturingDate,
      'expiry_date': expiryDate,
      'purchase_price': purchasePrice,
      'wholesale_price': wholesalePrice,
      'retail_price': retailPrice,
      'available_quantity': availableQuantity,
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory BatchModel.fromMap(Map<String, dynamic> map) {
    return BatchModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      batchNumber: map['batch_number'] as String? ?? 'DEFAULT',
      manufacturingDate: map['manufacturing_date'] as String?,
      expiryDate: map['expiry_date'] as String?,
      purchasePrice: (map['purchase_price'] as num? ?? 0.0).toDouble(),
      wholesalePrice: (map['wholesale_price'] as num? ?? 0.0).toDouble(),
      retailPrice: (map['retail_price'] as num? ?? 0.0).toDouble(),
      availableQuantity: (map['available_quantity'] as num? ?? 0.0).toDouble(),
      status: map['status'] as String? ?? 'active',
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
