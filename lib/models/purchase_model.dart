class PurchaseItemModel {
  final int? id;
  final int? purchaseId;
  final int productId;
  final String? productName;
  final String? productSku;
  final String? barcode;
  final double quantityOrdered;
  final double quantityReceived;
  final double purchasePrice;
  final double discount;
  final double gstRate;
  final double taxAmount;
  final double totalAmount;
  final String? batchNumber;
  final String? manufacturingDate;
  final String? expiryDate;
  final double? wholesalePrice;
  final String? imagePath;

  PurchaseItemModel({
    this.id,
    this.purchaseId,
    required this.productId,
    this.productName,
    this.productSku,
    this.barcode,
    required this.quantityOrdered,
    this.quantityReceived = 0.0,
    required this.purchasePrice,
    this.discount = 0.0,
    this.gstRate = 0.0,
    this.taxAmount = 0.0,
    required this.totalAmount,
    this.batchNumber,
    this.manufacturingDate,
    this.expiryDate,
    this.wholesalePrice,
    this.imagePath,
  });

  // Alias for backward compatibility
  double get quantity => quantityOrdered;
  double get unitPrice => purchasePrice;
  double get totalPrice => totalAmount;

  double get pendingQuantity {
    final diff = quantityOrdered - quantityReceived;
    return diff > 0 ? diff : 0.0;
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (purchaseId != null) 'purchase_id': purchaseId,
      'product_id': productId,
      'quantity_ordered': quantityOrdered,
      'quantity_received': quantityReceived,
      'quantity': quantityOrdered,
      'purchase_price': purchasePrice,
      'unit_price': purchasePrice,
      'discount': discount,
      'gst_rate': gstRate,
      'tax_amount': taxAmount,
      'total_amount': totalAmount,
      'total_price': totalAmount,
    };
  }

  factory PurchaseItemModel.fromMap(Map<String, dynamic> map) {
    final qtyOrd = (map['quantity_ordered'] as num? ?? map['quantity'] as num? ?? 0.0).toDouble();
    final qtyRec = (map['quantity_received'] as num? ?? 0.0).toDouble();
    final price = (map['purchase_price'] as num? ?? map['unit_price'] as num? ?? 0.0).toDouble();
    final tot = (map['total_amount'] as num? ?? map['total_price'] as num? ?? (qtyOrd * price)).toDouble();

    return PurchaseItemModel(
      id: map['id'] as int?,
      purchaseId: map['purchase_id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      barcode: map['barcode'] as String?,
      quantityOrdered: qtyOrd,
      quantityReceived: qtyRec,
      purchasePrice: price,
      discount: (map['discount'] as num? ?? 0.0).toDouble(),
      gstRate: (map['gst_rate'] as num? ?? 0.0).toDouble(),
      taxAmount: (map['tax_amount'] as num? ?? 0.0).toDouble(),
      totalAmount: tot,
      batchNumber: map['batch_number'] as String?,
      manufacturingDate: map['manufacturing_date'] as String?,
      expiryDate: map['expiry_date'] as String?,
      wholesalePrice: (map['wholesale_price'] as num?)?.toDouble(),
      imagePath: map['image_path'] as String?,
    );
  }

  PurchaseItemModel copyWith({
    int? id,
    int? purchaseId,
    int? productId,
    String? productName,
    String? productSku,
    String? barcode,
    double? quantityOrdered,
    double? quantityReceived,
    double? purchasePrice,
    double? discount,
    double? gstRate,
    double? taxAmount,
    double? totalAmount,
    String? batchNumber,
    String? manufacturingDate,
    String? expiryDate,
    double? wholesalePrice,
    String? imagePath,
  }) {
    return PurchaseItemModel(
      id: id ?? this.id,
      purchaseId: purchaseId ?? this.purchaseId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productSku: productSku ?? this.productSku,
      barcode: barcode ?? this.barcode,
      quantityOrdered: quantityOrdered ?? this.quantityOrdered,
      quantityReceived: quantityReceived ?? this.quantityReceived,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      discount: discount ?? this.discount,
      gstRate: gstRate ?? this.gstRate,
      taxAmount: taxAmount ?? this.taxAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      batchNumber: batchNumber ?? this.batchNumber,
      manufacturingDate: manufacturingDate ?? this.manufacturingDate,
      expiryDate: expiryDate ?? this.expiryDate,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      imagePath: imagePath ?? this.imagePath,
    );
  }
}

class PurchaseModel {
  final int? id;
  final String purchaseNumber;
  final String invoiceNumber;
  final int supplierId;
  final String? supplierName;
  final String? supplierInvoiceNumber;
  final String purchaseDate;
  final String? expectedDeliveryDate;
  final String? receivedDate;
  final String purchaseStatus; // Draft, Ordered, Partially Received, Received, Cancelled
  final double subtotal;
  final double discount;
  final double taxableAmount;
  final double tax;
  final double shippingCharges;
  final double additionalCharges;
  final double grandTotal;
  final double paidAmount;
  final String paymentStatus; // Paid, Partially Paid, Unpaid
  final String paymentMethod;
  final String? notes;
  final int createdBy;
  final String? createdByName;
  final String createdAt;
  final String updatedAt;
  final List<PurchaseItemModel> items;

  PurchaseModel({
    this.id,
    required this.purchaseNumber,
    required this.invoiceNumber,
    required this.supplierId,
    this.supplierName,
    this.supplierInvoiceNumber,
    required this.purchaseDate,
    this.expectedDeliveryDate,
    this.receivedDate,
    this.purchaseStatus = 'Received',
    this.subtotal = 0.0,
    this.discount = 0.0,
    this.taxableAmount = 0.0,
    this.tax = 0.0,
    this.shippingCharges = 0.0,
    this.additionalCharges = 0.0,
    required this.grandTotal,
    this.paidAmount = 0.0,
    required this.paymentStatus,
    this.paymentMethod = 'Cash',
    this.notes,
    required this.createdBy,
    this.createdByName,
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
  });

  double get dueAmount {
    final diff = grandTotal - paidAmount;
    return diff > 0 ? diff : 0.0;
  }

  bool get isDraft => purchaseStatus == 'Draft';
  bool get isOrdered => purchaseStatus == 'Ordered';
  bool get isPartiallyReceived => purchaseStatus == 'Partially Received';
  bool get isReceived => purchaseStatus == 'Received';
  bool get isCancelled => purchaseStatus == 'Cancelled';

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'purchase_number': purchaseNumber,
      'invoice_number': invoiceNumber,
      'supplier_id': supplierId,
      'supplier_invoice_number': supplierInvoiceNumber,
      'total_amount': grandTotal,
      'purchase_date': purchaseDate,
      'expected_delivery_date': expectedDeliveryDate,
      'received_date': receivedDate,
      'purchase_status': purchaseStatus,
      'subtotal': subtotal,
      'discount': discount,
      'taxable_amount': taxableAmount,
      'tax': tax,
      'shipping_charges': shippingCharges,
      'additional_charges': additionalCharges,
      'grand_total': grandTotal,
      'paid_amount': paidAmount,
      'payment_status': paymentStatus,
      'payment_method': paymentMethod,
      'notes': notes,
      'created_by': createdBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory PurchaseModel.fromMap(Map<String, dynamic> map, {List<PurchaseItemModel> items = const []}) {
    final invNum = map['invoice_number'] as String? ?? map['purchase_number'] as String? ?? '';
    final purNum = map['purchase_number'] as String? ?? invNum;

    return PurchaseModel(
      id: map['id'] as int?,
      purchaseNumber: purNum,
      invoiceNumber: invNum,
      supplierId: map['supplier_id'] as int? ?? 0,
      supplierName: map['supplier_name'] as String?,
      supplierInvoiceNumber: map['supplier_invoice_number'] as String?,
      purchaseDate: map['purchase_date'] as String? ?? '',
      expectedDeliveryDate: map['expected_delivery_date'] as String?,
      receivedDate: map['received_date'] as String?,
      purchaseStatus: map['purchase_status'] as String? ?? 'Received',
      subtotal: (map['subtotal'] as num? ?? map['total_amount'] as num? ?? 0.0).toDouble(),
      discount: (map['discount'] as num? ?? 0.0).toDouble(),
      taxableAmount: (map['taxable_amount'] as num? ?? 0.0).toDouble(),
      tax: (map['tax'] as num? ?? 0.0).toDouble(),
      shippingCharges: (map['shipping_charges'] as num? ?? 0.0).toDouble(),
      additionalCharges: (map['additional_charges'] as num? ?? 0.0).toDouble(),
      grandTotal: (map['grand_total'] as num? ?? 0.0).toDouble(),
      paidAmount: (map['paid_amount'] as num? ?? 0.0).toDouble(),
      paymentStatus: map['payment_status'] as String? ?? 'Unpaid',
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      notes: map['notes'] as String?,
      createdBy: map['created_by'] as int? ?? 1,
      createdByName: map['created_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      items: items,
    );
  }

  PurchaseModel copyWith({
    int? id,
    String? purchaseNumber,
    String? invoiceNumber,
    int? supplierId,
    String? supplierName,
    String? supplierInvoiceNumber,
    String? purchaseDate,
    String? expectedDeliveryDate,
    String? receivedDate,
    String? purchaseStatus,
    double? subtotal,
    double? discount,
    double? taxableAmount,
    double? tax,
    double? shippingCharges,
    double? additionalCharges,
    double? grandTotal,
    double? paidAmount,
    String? paymentStatus,
    String? paymentMethod,
    String? notes,
    int? createdBy,
    String? createdByName,
    String? createdAt,
    String? updatedAt,
    List<PurchaseItemModel>? items,
  }) {
    return PurchaseModel(
      id: id ?? this.id,
      purchaseNumber: purchaseNumber ?? this.purchaseNumber,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      supplierId: supplierId ?? this.supplierId,
      supplierName: supplierName ?? this.supplierName,
      supplierInvoiceNumber: supplierInvoiceNumber ?? this.supplierInvoiceNumber,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      expectedDeliveryDate: expectedDeliveryDate ?? this.expectedDeliveryDate,
      receivedDate: receivedDate ?? this.receivedDate,
      purchaseStatus: purchaseStatus ?? this.purchaseStatus,
      subtotal: subtotal ?? this.subtotal,
      discount: discount ?? this.discount,
      taxableAmount: taxableAmount ?? this.taxableAmount,
      tax: tax ?? this.tax,
      shippingCharges: shippingCharges ?? this.shippingCharges,
      additionalCharges: additionalCharges ?? this.additionalCharges,
      grandTotal: grandTotal ?? this.grandTotal,
      paidAmount: paidAmount ?? this.paidAmount,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      createdByName: createdByName ?? this.createdByName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      items: items ?? this.items,
    );
  }
}
