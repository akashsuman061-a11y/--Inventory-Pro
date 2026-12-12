class ProductSupplierModel {
  final int? id;
  final int productId;
  final String? productName;
  final String? productSku;
  final int supplierId;
  final String? supplierName;
  final String? supplierProductCode;
  final double lastPurchasePrice;
  final double previousPurchasePrice;
  final bool preferredSupplier;
  final double minOrderQuantity;
  final String? lastPurchaseDate;
  final String createdAt;
  final String updatedAt;

  ProductSupplierModel({
    this.id,
    required this.productId,
    this.productName,
    this.productSku,
    required this.supplierId,
    this.supplierName,
    this.supplierProductCode,
    this.lastPurchasePrice = 0.0,
    this.previousPurchasePrice = 0.0,
    this.preferredSupplier = false,
    this.minOrderQuantity = 1.0,
    this.lastPurchaseDate,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'supplier_id': supplierId,
      'supplier_product_code': supplierProductCode,
      'last_purchase_price': lastPurchasePrice,
      'previous_purchase_price': previousPurchasePrice,
      'preferred_supplier': preferredSupplier ? 1 : 0,
      'min_order_quantity': minOrderQuantity,
      'last_purchase_date': lastPurchaseDate,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory ProductSupplierModel.fromMap(Map<String, dynamic> map) {
    return ProductSupplierModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
      supplierId: map['supplier_id'] as int? ?? 0,
      supplierName: map['supplier_name'] as String?,
      supplierProductCode: map['supplier_product_code'] as String?,
      lastPurchasePrice: (map['last_purchase_price'] as num? ?? 0.0).toDouble(),
      previousPurchasePrice: (map['previous_purchase_price'] as num? ?? 0.0).toDouble(),
      preferredSupplier: (map['preferred_supplier'] as int? ?? 0) == 1,
      minOrderQuantity: (map['min_order_quantity'] as num? ?? 1.0).toDouble(),
      lastPurchaseDate: map['last_purchase_date'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
