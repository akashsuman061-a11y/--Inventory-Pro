class StockTransactionModel {
  final int? id;
  final int productId;
  final String? productName;
  final String? productSku;
  final String? imagePath;
  final int? batchId;
  final String? batchNumber;
  final String transactionType;
  final double quantity;
  final double quantityIn;
  final double quantityOut;
  final double previousBalance;
  final double newBalance;
  final String? referenceType;
  final int? referenceId;
  final String? notes;
  final int? warehouseId;
  final String? warehouseName;
  final int createdBy;
  final String? createdByName;
  final String createdAt;

  StockTransactionModel({
    this.id,
    required this.productId,
    this.productName,
    this.productSku,
    this.imagePath,
    this.batchId,
    this.batchNumber,
    required this.transactionType,
    required this.quantity,
    this.quantityIn = 0.0,
    this.quantityOut = 0.0,
    this.previousBalance = 0.0,
    this.newBalance = 0.0,
    this.referenceType,
    this.referenceId,
    this.notes,
    this.warehouseId,
    this.warehouseName,
    required this.createdBy,
    this.createdByName,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'batch_id': batchId,
      'batch_number': batchNumber,
      'transaction_type': transactionType,
      'quantity': quantity,
      'quantity_in': quantityIn,
      'quantity_out': quantityOut,
      'previous_balance': previousBalance,
      'new_balance': newBalance,
      'reference_type': referenceType,
      'reference_id': referenceId,
      'notes': notes,
      'warehouse_id': warehouseId,
      'created_by': createdBy,
      'created_at': createdAt,
    };
  }

  factory StockTransactionModel.fromMap(Map<String, dynamic> map) {
    final qty = (map['quantity'] as num? ?? 0.0).toDouble();
    double qIn = (map['quantity_in'] as num? ?? 0.0).toDouble();
    double qOut = (map['quantity_out'] as num? ?? 0.0).toDouble();

    if (qIn == 0.0 && qOut == 0.0) {
      if (qty >= 0) {
        qIn = qty;
      } else {
        qOut = qty.abs();
      }
    }

    return StockTransactionModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      imagePath: map['image_path'] as String?,
      batchId: map['batch_id'] as int?,
      batchNumber: map['batch_number'] as String?,
      transactionType: map['transaction_type'] as String? ?? 'Stock Adjustment',
      quantity: qty,
      quantityIn: qIn,
      quantityOut: qOut,
      previousBalance: (map['previous_balance'] as num? ?? 0.0).toDouble(),
      newBalance: (map['new_balance'] as num? ?? 0.0).toDouble(),
      referenceType: map['reference_type'] as String?,
      referenceId: map['reference_id'] as int?,
      notes: map['notes'] as String?,
      warehouseId: map['warehouse_id'] as int?,
      warehouseName: map['warehouse_name'] as String?,
      createdBy: map['created_by'] as int? ?? 1,
      createdByName: map['created_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
