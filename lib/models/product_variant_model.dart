class ProductVariantModel {
  final int? id;
  final int productId;
  final String variantName;
  final String? sku;
  final String? barcode;
  final double additionalPrice;
  final double stock;

  ProductVariantModel({
    this.id,
    required this.productId,
    required this.variantName,
    this.sku,
    this.barcode,
    this.additionalPrice = 0.0,
    this.stock = 0.0,
  });

  factory ProductVariantModel.fromMap(Map<String, dynamic> map) {
    return ProductVariantModel(
      id: map['id'] as int?,
      productId: map['product_id'] as int? ?? 0,
      variantName: map['variant_name'] as String? ?? '',
      sku: map['sku'] as String?,
      barcode: map['barcode'] as String?,
      additionalPrice: (map['additional_price'] as num? ?? 0.0).toDouble(),
      stock: (map['stock'] as num? ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'variant_name': variantName,
      'sku': sku,
      'barcode': barcode,
      'additional_price': additionalPrice,
      'stock': stock,
    };
  }

  ProductVariantModel copyWith({
    int? id,
    int? productId,
    String? variantName,
    String? sku,
    String? barcode,
    double? additionalPrice,
    double? stock,
  }) {
    return ProductVariantModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      variantName: variantName ?? this.variantName,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      additionalPrice: additionalPrice ?? this.additionalPrice,
      stock: stock ?? this.stock,
    );
  }
}
