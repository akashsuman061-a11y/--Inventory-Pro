class SupplierPaymentModel {
  final int? id;
  final String paymentNumber;
  final int supplierId;
  final String? supplierName;
  final int? purchaseId;
  final String? purchaseNumber;
  final String paymentDate;
  final double amount;
  final String paymentMethod;
  final String? transactionReference;
  final String? notes;
  final int createdBy;
  final String createdAt;

  SupplierPaymentModel({
    this.id,
    required this.paymentNumber,
    required this.supplierId,
    this.supplierName,
    this.purchaseId,
    this.purchaseNumber,
    required this.paymentDate,
    required this.amount,
    required this.paymentMethod,
    this.transactionReference,
    this.notes,
    this.createdBy = 1,
    required this.createdAt,
  });

  bool get isAdvance => purchaseId == null;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'payment_number': paymentNumber,
      'supplier_id': supplierId,
      'purchase_id': purchaseId,
      'payment_date': paymentDate,
      'amount': amount,
      'payment_method': paymentMethod,
      'transaction_reference': transactionReference,
      'notes': notes,
      'created_by': createdBy,
      'created_at': createdAt,
    };
  }

  factory SupplierPaymentModel.fromMap(Map<String, dynamic> map) {
    return SupplierPaymentModel(
      id: map['id'] as int?,
      paymentNumber: map['payment_number'] as String? ?? '',
      supplierId: map['supplier_id'] as int? ?? 0,
      supplierName: map['supplier_name'] as String?,
      purchaseId: map['purchase_id'] as int?,
      purchaseNumber: map['purchase_number'] as String?,
      paymentDate: map['payment_date'] as String? ?? '',
      amount: (map['amount'] as num? ?? 0.0).toDouble(),
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      transactionReference: map['transaction_reference'] as String?,
      notes: map['notes'] as String?,
      createdBy: map['created_by'] as int? ?? 1,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
