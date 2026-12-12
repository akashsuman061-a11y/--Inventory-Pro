class SupplierLedgerModel {
  final int? id;
  final int supplierId;
  final String transactionType;
  final double amount;
  final int? referenceId;
  final String? description;
  final double balanceAfter;
  final String transactionDate;
  final String createdAt;

  SupplierLedgerModel({
    this.id,
    required this.supplierId,
    required this.transactionType,
    required this.amount,
    this.referenceId,
    this.description,
    required this.balanceAfter,
    required this.transactionDate,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'supplier_id': supplierId,
      'transaction_type': transactionType,
      'amount': amount,
      'reference_id': referenceId,
      'description': description,
      'balance_after': balanceAfter,
      'transaction_date': transactionDate,
      'created_at': createdAt,
    };
  }

  factory SupplierLedgerModel.fromMap(Map<String, dynamic> map) {
    return SupplierLedgerModel(
      id: map['id'] as int?,
      supplierId: map['supplier_id'] as int? ?? 0,
      transactionType: map['transaction_type'] as String? ?? 'Purchase Credit',
      amount: (map['amount'] as num? ?? 0.0).toDouble(),
      referenceId: map['reference_id'] as int?,
      description: map['description'] as String?,
      balanceAfter: (map['balance_after'] as num? ?? 0.0).toDouble(),
      transactionDate: map['transaction_date'] as String? ?? '',
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
