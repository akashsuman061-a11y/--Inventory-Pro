import 'batch_model.dart';

class ProductModel {
  final int? id;
  final String name;
  final String sku;
  final String? barcode;
  final String? hsnSac;
  final int categoryId;
  final String? categoryName;
  final int? subcategoryId;
  final String? subcategoryName;
  final int? parentProductId;
  final String? variantName;
  final double purchasePrice;
  final double sellingPrice;
  final double wholesalePrice;
  final double gstRate;
  final String? brand;
  final double currentStock;
  final double minStock;
  final String unit;
  final String? description;
  final String? imagePath;
  final String status;
  final bool isDeleted;
  final String createdAt;
  final String updatedAt;
  final List<BatchModel> batches;

  ProductModel({
    this.id,
    required this.name,
    required this.sku,
    this.barcode,
    this.hsnSac,
    required this.categoryId,
    this.categoryName,
    this.subcategoryId,
    this.subcategoryName,
    this.parentProductId,
    this.variantName,
    required this.purchasePrice,
    required this.sellingPrice,
    this.wholesalePrice = 0.0,
    this.gstRate = 0.0,
    this.brand,
    required this.currentStock,
    required this.minStock,
    this.unit = 'pcs',
    this.description,
    this.imagePath,
    this.status = 'active',
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.batches = const [],
  });

  bool get isLowStock => currentStock <= minStock && currentStock > 0;
  bool get isOutOfStock => currentStock <= 0;
  double get totalValue => currentStock * purchasePrice;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'sku': sku,
      'barcode': barcode,
      'hsn_sac': hsnSac,
      'category_id': categoryId,
      'subcategory_id': subcategoryId,
      'parent_product_id': parentProductId,
      'variant_name': variantName,
      'purchase_price': purchasePrice,
      'selling_price': sellingPrice,
      'wholesale_price': wholesalePrice,
      'gst_rate': gstRate,
      'brand': brand,
      'current_stock': currentStock,
      'min_stock': minStock,
      'unit': unit,
      'description': description,
      'image_path': imagePath,
      'status': status,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory ProductModel.fromMap(Map<String, dynamic> map, {List<BatchModel> batches = const []}) {
    return ProductModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      sku: map['sku'] as String? ?? '',
      barcode: map['barcode'] as String?,
      hsnSac: map['hsn_sac'] as String?,
      categoryId: map['category_id'] as int? ?? 1,
      categoryName: map['category_name'] as String?,
      subcategoryId: map['subcategory_id'] as int?,
      subcategoryName: map['subcategory_name'] as String?,
      parentProductId: map['parent_product_id'] as int?,
      variantName: map['variant_name'] as String?,
      purchasePrice: (map['purchase_price'] as num? ?? 0.0).toDouble(),
      sellingPrice: (map['selling_price'] as num? ?? 0.0).toDouble(),
      wholesalePrice: (map['wholesale_price'] as num? ?? 0.0).toDouble(),
      gstRate: (map['gst_rate'] as num? ?? 0.0).toDouble(),
      brand: map['brand'] as String?,
      currentStock: (map['current_stock'] as num? ?? 0.0).toDouble(),
      minStock: (map['min_stock'] as num? ?? 0.0).toDouble(),
      unit: map['unit'] as String? ?? 'pcs',
      description: map['description'] as String?,
      imagePath: map['image_path'] as String?,
      status: map['status'] as String? ?? 'active',
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      batches: batches,
    );
  }

  ProductModel copyWith({
    int? id,
    String? name,
    String? sku,
    String? barcode,
    String? hsnSac,
    int? categoryId,
    String? categoryName,
    int? subcategoryId,
    String? subcategoryName,
    int? parentProductId,
    String? variantName,
    double? purchasePrice,
    double? sellingPrice,
    double? wholesalePrice,
    double? gstRate,
    String? brand,
    double? currentStock,
    double? minStock,
    String? unit,
    String? description,
    String? imagePath,
    String? status,
    bool? isDeleted,
    String? createdAt,
    String? updatedAt,
    List<BatchModel>? batches,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      hsnSac: hsnSac ?? this.hsnSac,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      subcategoryId: subcategoryId ?? this.subcategoryId,
      subcategoryName: subcategoryName ?? this.subcategoryName,
      parentProductId: parentProductId ?? this.parentProductId,
      variantName: variantName ?? this.variantName,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      gstRate: gstRate ?? this.gstRate,
      brand: brand ?? this.brand,
      currentStock: currentStock ?? this.currentStock,
      minStock: minStock ?? this.minStock,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      imagePath: imagePath ?? this.imagePath,
      status: status ?? this.status,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      batches: batches ?? this.batches,
    );
  }
}
