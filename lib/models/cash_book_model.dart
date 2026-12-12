class CashBookModel {
  final int? id;
  final String entryDate;
  final String entryType;
  final double amount;
  final String? referenceType;
  final int? referenceId;
  final String? description;
  final double runningCashBalance;
  final int createdBy;
  final String createdAt;

  CashBookModel({
    this.id,
    required this.entryDate,
    required this.entryType,
    required this.amount,
    this.referenceType,
    this.referenceId,
    this.description,
    required this.runningCashBalance,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'entry_date': entryDate,
      'entry_type': entryType,
      'amount': amount,
      'reference_type': referenceType,
      'reference_id': referenceId,
      'description': description,
      'running_cash_balance': runningCashBalance,
      'created_by': createdBy,
      'created_at': createdAt,
    };
  }

  factory CashBookModel.fromMap(Map<String, dynamic> map) {
    return CashBookModel(
      id: map['id'] as int?,
      entryDate: map['entry_date'] as String? ?? '',
      entryType: map['entry_type'] as String? ?? 'Cash Sale',
      amount: (map['amount'] as num? ?? 0.0).toDouble(),
      referenceType: map['reference_type'] as String?,
      referenceId: map['reference_id'] as int?,
      description: map['description'] as String?,
      runningCashBalance: (map['running_cash_balance'] as num? ?? 0.0).toDouble(),
      createdBy: map['created_by'] as int? ?? 1,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}
