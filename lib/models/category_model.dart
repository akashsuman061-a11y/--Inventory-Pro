class CategoryModel {
  final int? id;
  final String name;
  final String? description;
  final String? iconName;
  final String? imagePath;
  final int? parentId;
  final String? parentName;
  final int productCount;
  final double stockValue;
  final bool isDeleted;
  final String createdAt;
  final String updatedAt;

  CategoryModel({
    this.id,
    required this.name,
    this.description,
    this.iconName,
    this.imagePath,
    this.parentId,
    this.parentName,
    this.productCount = 0,
    this.stockValue = 0.0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isSubcategory => parentId != null;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'description': description,
      'icon_name': iconName,
      'image_path': imagePath,
      'parent_id': parentId,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory CategoryModel.fromMap(Map<String, dynamic> map) {
    return CategoryModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      description: map['description'] as String?,
      iconName: map['icon_name'] as String?,
      imagePath: map['image_path'] as String?,
      parentId: map['parent_id'] as int?,
      parentName: map['parent_name'] as String?,
      productCount: map['product_count'] as int? ?? 0,
      stockValue: (map['stock_value'] as num? ?? 0.0).toDouble(),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
