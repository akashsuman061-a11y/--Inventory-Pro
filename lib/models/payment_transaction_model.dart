class PaymentTransactionModel {
  final int? id;
  final String referenceType;
  final int referenceId;
  final String paymentMethod;
  final double amount;
  final String? transactionReference;
  final String paymentDate;
  final int createdBy;
  final String createdAt;
  final String status;
  final String? notes;
  final String? invoiceNumber;
  final String? partyName;
  final String? reversalReason;
  final String? reversalDate;
  final String? allocatedInvoices;

  PaymentTransactionModel({
    this.id,
    required this.referenceType,
    required this.referenceId,
    required this.paymentMethod,
    required this.amount,
    this.transactionReference,
    required this.paymentDate,
    required this.createdBy,
    required this.createdAt,
    this.status = 'Completed',
    this.notes,
    this.invoiceNumber,
    this.partyName,
    this.reversalReason,
    this.reversalDate,
    this.allocatedInvoices,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'reference_type': referenceType,
      'reference_id': referenceId,
      'payment_method': paymentMethod,
      'amount': amount,
      'transaction_reference': transactionReference,
      'payment_date': paymentDate,
      'created_by': createdBy,
      'created_at': createdAt,
      'status': status,
      'notes': notes,
      'invoice_number': invoiceNumber,
      'party_name': partyName,
      'reversal_reason': reversalReason,
      'reversal_date': reversalDate,
      'allocated_invoices': allocatedInvoices,
    };
  }

  factory PaymentTransactionModel.fromMap(Map<String, dynamic> map) {
    return PaymentTransactionModel(
      id: map['id'] as int?,
      referenceType: map['reference_type'] as String? ?? 'sale',
      referenceId: map['reference_id'] as int? ?? 0,
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      amount: (map['amount'] as num? ?? 0.0).toDouble(),
      transactionReference: map['transaction_reference'] as String?,
      paymentDate: map['payment_date'] as String? ?? '',
      createdBy: map['created_by'] as int? ?? 1,
      createdAt: map['created_at'] as String? ?? '',
      status: map['status'] as String? ?? 'Completed',
      notes: map['notes'] as String?,
      invoiceNumber: map['invoice_number'] as String?,
      partyName: map['party_name'] as String?,
      reversalReason: map['reversal_reason'] as String?,
      reversalDate: map['reversal_date'] as String?,
      allocatedInvoices: map['allocated_invoices'] as String?,
    );
  }
}
