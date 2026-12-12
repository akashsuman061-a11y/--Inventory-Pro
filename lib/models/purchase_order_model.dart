class PurchaseOrderItemModel {
  final int? id;
  final int purchaseOrderId;
  final int productId;
  final String? productName;
  final String? productSku;
  final double orderedQty;
  final double receivedQty;
  final double damagedQty;
  final double purchasePrice;

  PurchaseOrderItemModel({
    this.id,
    required this.purchaseOrderId,
    required this.productId,
    this.productName,
    this.productSku,
    required this.orderedQty,
    this.receivedQty = 0.0,
    this.damagedQty = 0.0,
    required this.purchasePrice,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'purchase_order_id': purchaseOrderId,
      'product_id': productId,
      'ordered_qty': orderedQty,
      'received_qty': receivedQty,
      'damaged_qty': damagedQty,
      'purchase_price': purchasePrice,
    };
  }

  factory PurchaseOrderItemModel.fromMap(Map<String, dynamic> map) {
    return PurchaseOrderItemModel(
      id: map['id'] as int?,
      purchaseOrderId: map['purchase_order_id'] as int? ?? 0,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      orderedQty: (map['ordered_qty'] as num? ?? 0.0).toDouble(),
      receivedQty: (map['received_qty'] as num? ?? 0.0).toDouble(),
      damagedQty: (map['damaged_qty'] as num? ?? 0.0).toDouble(),
      purchasePrice: (map['purchase_price'] as num? ?? 0.0).toDouble(),
    );
  }
}

class PurchaseOrderModel {
  final int? id;
  final int? supplierId;
  final String? supplierName;
  final String orderNumber;
  final String status; // 'draft', 'ordered', 'partially_received', 'received', 'cancelled'
  final String? expectedArrivalDate;
  final String? invoiceNumber;
  final String? notes;
  final double totalAmount;
  final int createdBy;
  final String? createdByName;
  final String createdAt;
  final String updatedAt;
  final List<PurchaseOrderItemModel> items;

  PurchaseOrderModel({
    this.id,
    this.supplierId,
    this.supplierName,
    required this.orderNumber,
    this.status = 'ordered',
    this.expectedArrivalDate,
    this.invoiceNumber,
    this.notes,
    this.totalAmount = 0.0,
    required this.createdBy,
    this.createdByName,
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'supplier_id': supplierId,
      'order_number': orderNumber,
      'status': status,
      'expected_arrival_date': expectedArrivalDate,
      'invoice_number': invoiceNumber,
      'notes': notes,
      'total_amount': totalAmount,
      'created_by': createdBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory PurchaseOrderModel.fromMap(Map<String, dynamic> map, {List<PurchaseOrderItemModel> items = const []}) {
    return PurchaseOrderModel(
      id: map['id'] as int?,
      supplierId: map['supplier_id'] as int?,
      supplierName: map['supplier_name'] as String?,
      orderNumber: map['order_number'] as String? ?? '',
      status: map['status'] as String? ?? 'ordered',
      expectedArrivalDate: map['expected_arrival_date'] as String?,
      invoiceNumber: map['invoice_number'] as String?,
      notes: map['notes'] as String?,
      totalAmount: (map['total_amount'] as num? ?? 0.0).toDouble(),
      createdBy: map['created_by'] as int? ?? 1,
      createdByName: map['created_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      items: items,
    );
  }
}
