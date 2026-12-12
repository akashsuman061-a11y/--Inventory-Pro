class PurchaseReturnItemModel {
  final int? id;
  final int? returnId;
  final int productId;
  final String? productName;
  final String? productSku;
  final double returnQuantity;
  final double unitPrice;
  final double taxAmount;
  final double totalAmount;
  final String? returnReason;

  PurchaseReturnItemModel({
    this.id,
    this.returnId,
    required this.productId,
    this.productName,
    this.productSku,
    required this.returnQuantity,
    required this.unitPrice,
    this.taxAmount = 0.0,
    required this.totalAmount,
    this.returnReason,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (returnId != null) 'return_id': returnId,
      'product_id': productId,
      'return_quantity': returnQuantity,
      'unit_price': unitPrice,
      'tax_amount': taxAmount,
      'total_amount': totalAmount,
      'return_reason': returnReason,
    };
  }

  factory PurchaseReturnItemModel.fromMap(Map<String, dynamic> map) {
    return PurchaseReturnItemModel(
      id: map['id'] as int?,
      returnId: map['return_id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      returnQuantity: (map['return_quantity'] as num? ?? 0.0).toDouble(),
      unitPrice: (map['unit_price'] as num? ?? 0.0).toDouble(),
      taxAmount: (map['tax_amount'] as num? ?? 0.0).toDouble(),
      totalAmount: (map['total_amount'] as num? ?? 0.0).toDouble(),
      returnReason: map['return_reason'] as String?,
    );
  }
}

class PurchaseReturnModel {
  final int? id;
  final String returnNumber;
  final int purchaseId;
  final String? purchaseNumber;
  final int supplierId;
  final String? supplierName;
  final String returnDate;
  final double refundAmount;
  final String? creditNoteNumber;
  final String? notes;
  final int createdBy;
  final String createdAt;
  final List<PurchaseReturnItemModel> items;

  PurchaseReturnModel({
    this.id,
    required this.returnNumber,
    required this.purchaseId,
    this.purchaseNumber,
    required this.supplierId,
    this.supplierName,
    required this.returnDate,
    this.refundAmount = 0.0,
    this.creditNoteNumber,
    this.notes,
    this.createdBy = 1,
    required this.createdAt,
    this.items = const [],
  });

  double get totalReturnQuantity => items.fold(0.0, (sum, i) => sum + i.returnQuantity);

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'return_number': returnNumber,
      'purchase_id': purchaseId,
      'supplier_id': supplierId,
      'return_date': returnDate,
      'refund_amount': refundAmount,
      'credit_note_number': creditNoteNumber,
      'notes': notes,
      'created_by': createdBy,
      'created_at': createdAt,
    };
  }

  factory PurchaseReturnModel.fromMap(Map<String, dynamic> map, {List<PurchaseReturnItemModel> items = const []}) {
    return PurchaseReturnModel(
      id: map['id'] as int?,
      returnNumber: map['return_number'] as String? ?? '',
      purchaseId: map['purchase_id'] as int? ?? 0,
      purchaseNumber: map['purchase_number'] as String?,
      supplierId: map['supplier_id'] as int? ?? 0,
      supplierName: map['supplier_name'] as String?,
      returnDate: map['return_date'] as String? ?? '',
      refundAmount: (map['refund_amount'] as num? ?? 0.0).toDouble(),
      creditNoteNumber: map['credit_note_number'] as String?,
      notes: map['notes'] as String?,
      createdBy: map['created_by'] as int? ?? 1,
      createdAt: map['created_at'] as String? ?? '',
      items: items,
    );
  }
}
