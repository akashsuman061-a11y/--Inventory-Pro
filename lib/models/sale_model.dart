import 'payment_transaction_model.dart';

class SaleItemModel {
  final int? id;
  final int? saleId;
  final int productId;
  final String? productName;
  final String? productSku;
  final int? batchId;
  final String? batchNumber;
  final double gstRate;
  final double gstAmount;
  final double discountAmount;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final String? hsnSac;
  final double cgstAmount;
  final double sgstAmount;
  final double igstAmount;
  final String gstType;

  SaleItemModel({
    this.id,
    this.saleId,
    required this.productId,
    this.productName,
    this.productSku,
    this.batchId,
    this.batchNumber,
    this.gstRate = 0.0,
    this.gstAmount = 0.0,
    this.discountAmount = 0.0,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.hsnSac,
    this.cgstAmount = 0.0,
    this.sgstAmount = 0.0,
    this.igstAmount = 0.0,
    this.gstType = 'CGST+SGST',
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (saleId != null) 'sale_id': saleId,
      'product_id': productId,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'gst_rate': gstRate,
      'gst_amount': gstAmount,
      'discount_amount': discountAmount,
      if (batchId != null) 'batch_id': batchId,
      if (batchNumber != null) 'batch_number': batchNumber,
      if (hsnSac != null) 'hsn_sac': hsnSac,
      'cgst_amount': cgstAmount,
      'sgst_amount': sgstAmount,
      'igst_amount': igstAmount,
      'gst_type': gstType,
    };
  }

  factory SaleItemModel.fromMap(Map<String, dynamic> map) {
    return SaleItemModel(
      id: map['id'] as int?,
      saleId: map['sale_id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      batchId: map['batch_id'] as int?,
      batchNumber: map['batch_number'] as String?,
      gstRate: (map['gst_rate'] as num? ?? 0.0).toDouble(),
      gstAmount: (map['gst_amount'] as num? ?? 0.0).toDouble(),
      discountAmount: (map['discount_amount'] as num? ?? 0.0).toDouble(),
      quantity: (map['quantity'] as num? ?? 0.0).toDouble(),
      unitPrice: (map['unit_price'] as num? ?? 0.0).toDouble(),
      totalPrice: (map['total_price'] as num? ?? 0.0).toDouble(),
      hsnSac: map['hsn_sac'] as String?,
      cgstAmount: (map['cgst_amount'] as num? ?? 0.0).toDouble(),
      sgstAmount: (map['sgst_amount'] as num? ?? 0.0).toDouble(),
      igstAmount: (map['igst_amount'] as num? ?? 0.0).toDouble(),
      gstType: map['gst_type'] as String? ?? 'CGST+SGST',
    );
  }
}

class SaleModel {
  final int? id;
  final String invoiceNumber;
  final int? customerId;
  final String? customerName;
  final double totalAmount;
  final double discount;
  final double tax;
  final double roundOff;
  final double grandTotal;
  final double paidAmount;
  final String paymentStatus;
  final String paymentMethod;
  final String saleDate;
  final String? notes;
  final String pricingType;
  final int createdBy;
  final String? createdByName;
  final String createdAt;
  final String updatedAt;
  final List<SaleItemModel> items;
  final List<PaymentTransactionModel> payments;

  SaleModel({
    this.id,
    required this.invoiceNumber,
    this.customerId,
    this.customerName,
    required this.totalAmount,
    this.discount = 0.0,
    this.tax = 0.0,
    this.roundOff = 0.0,
    required this.grandTotal,
    this.paidAmount = 0.0,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.saleDate,
    this.notes,
    this.pricingType = 'Retail',
    required this.createdBy,
    this.createdByName,
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
    this.payments = const [],
  });

  double get dueAmount => grandTotal - paidAmount;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'invoice_number': invoiceNumber,
      'customer_id': customerId,
      'total_amount': totalAmount,
      'discount': discount,
      'tax': tax,
      'round_off': roundOff,
      'grand_total': grandTotal,
      'paid_amount': paidAmount,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'sale_date': saleDate,
      'notes': notes,
      'pricing_type': pricingType,
      'created_by': createdBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory SaleModel.fromMap(
    Map<String, dynamic> map, {
    List<SaleItemModel> items = const [],
    List<PaymentTransactionModel> payments = const [],
  }) {
    return SaleModel(
      id: map['id'] as int?,
      invoiceNumber: map['invoice_number'] as String? ?? '',
      customerId: map['customer_id'] as int?,
      customerName: map['customer_name'] as String?,
      totalAmount: (map['total_amount'] as num? ?? 0.0).toDouble(),
      discount: (map['discount'] as num? ?? 0.0).toDouble(),
      tax: (map['tax'] as num? ?? 0.0).toDouble(),
      roundOff: (map['round_off'] as num? ?? 0.0).toDouble(),
      grandTotal: (map['grand_total'] as num? ?? 0.0).toDouble(),
      paidAmount: (map['paid_amount'] as num? ?? 0.0).toDouble(),
      paymentStatus: map['payment_status'] as String? ?? 'Paid',
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      saleDate: map['sale_date'] as String? ?? '',
      notes: map['notes'] as String?,
      pricingType: map['pricing_type'] as String? ?? 'Retail',
      createdBy: map['created_by'] as int? ?? 1,
      createdByName: map['created_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      items: items,
      payments: payments,
    );
  }
}
