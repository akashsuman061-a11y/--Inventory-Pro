class CustomerModel {
  final int? id;
  final String name;
  final String? phone;
  final String? alternateMobile;
  final String? email;
  final String? address;
  final String? city;
  final String? state;
  final String? pincode;
  final String? gstin;
  final String customerType; // 'Regular', 'VIP', 'Wholesale', etc.
  final double openingBalance;
  final double creditLimit;
  final double rewardPoints;
  final String? notes;
  final bool isActive;
  final double balance;
  final bool isDeleted;
  final String createdAt;
  final String updatedAt;

  CustomerModel({
    this.id,
    required this.name,
    this.phone,
    this.alternateMobile,
    this.email,
    this.address,
    this.city,
    this.state,
    this.pincode,
    this.gstin,
    this.customerType = 'Regular',
    this.openingBalance = 0.0,
    this.creditLimit = 0.0,
    this.rewardPoints = 0.0,
    this.notes,
    this.isActive = true,
    this.balance = 0.0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  double get availableCredit => (creditLimit - balance).clamp(0.0, double.infinity);
  bool get isCreditLimitExceeded => creditLimit > 0 && balance > creditLimit;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'phone': phone,
      'alternate_mobile': alternateMobile,
      'email': email,
      'address': address,
      'city': city,
      'state': state,
      'pincode': pincode,
      'gstin': gstin,
      'customer_type': customerType,
      'opening_balance': openingBalance,
      'credit_limit': creditLimit,
      'reward_points': rewardPoints,
      'notes': notes,
      'is_active': isActive ? 1 : 0,
      'balance': balance,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory CustomerModel.fromMap(Map<String, dynamic> map) {
    return CustomerModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String?,
      alternateMobile: map['alternate_mobile'] as String?,
      email: map['email'] as String?,
      address: map['address'] as String?,
      city: map['city'] as String?,
      state: map['state'] as String?,
      pincode: map['pincode'] as String?,
      gstin: map['gstin'] as String?,
      customerType: map['customer_type'] as String? ?? 'Regular',
      openingBalance: (map['opening_balance'] as num? ?? 0.0).toDouble(),
      creditLimit: (map['credit_limit'] as num? ?? 0.0).toDouble(),
      rewardPoints: (map['reward_points'] as num? ?? 0.0).toDouble(),
      notes: map['notes'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      balance: (map['balance'] as num? ?? 0.0).toDouble(),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }

  CustomerModel copyWith({
    int? id,
    String? name,
    String? phone,
    String? alternateMobile,
    String? email,
    String? address,
    String? city,
    String? state,
    String? pincode,
    String? gstin,
    String? customerType,
    double? openingBalance,
    double? creditLimit,
    double? rewardPoints,
    String? notes,
    bool? isActive,
    double? balance,
    bool? isDeleted,
    String? createdAt,
    String? updatedAt,
  }) {
    return CustomerModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      alternateMobile: alternateMobile ?? this.alternateMobile,
      email: email ?? this.email,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      gstin: gstin ?? this.gstin,
      customerType: customerType ?? this.customerType,
      openingBalance: openingBalance ?? this.openingBalance,
      creditLimit: creditLimit ?? this.creditLimit,
      rewardPoints: rewardPoints ?? this.rewardPoints,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      balance: balance ?? this.balance,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
