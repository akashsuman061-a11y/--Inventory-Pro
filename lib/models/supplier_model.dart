class SupplierModel {
  final int? id;
  final String? supplierCode;
  final String name;
  final String? companyName;
  final String? contactPerson;
  final String? phone;
  final String? mobileNumber;
  final String? whatsappNumber;
  final String? email;
  final String? gstin;
  final String? panNumber;
  final String? address;
  final String? city;
  final String? state;
  final String? pinCode;
  final double openingBalance;
  final String? paymentTerms;
  final String? notes;
  final String status;
  final double balance;
  final bool isDeleted;
  final String createdAt;
  final String updatedAt;

  // Joined / Computed Aggregates
  final double totalPurchases;
  final double totalPaid;
  final double outstandingBalance;
  final double totalReturns;
  final String? lastPurchaseDate;

  SupplierModel({
    this.id,
    this.supplierCode,
    required this.name,
    this.companyName,
    this.contactPerson,
    this.phone,
    this.mobileNumber,
    this.whatsappNumber,
    this.email,
    this.gstin,
    this.panNumber,
    this.address,
    this.city,
    this.state,
    this.pinCode,
    this.openingBalance = 0.0,
    this.paymentTerms,
    this.notes,
    this.status = 'active',
    this.balance = 0.0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.totalPurchases = 0.0,
    this.totalPaid = 0.0,
    this.outstandingBalance = 0.0,
    this.totalReturns = 0.0,
    this.lastPurchaseDate,
  });

  String get effectivePhone => (mobileNumber != null && mobileNumber!.isNotEmpty)
      ? mobileNumber!
      : (phone ?? '');

  bool get isActive => status == 'active' && !isDeleted;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'supplier_code': supplierCode,
      'name': name,
      'company_name': companyName,
      'contact_person': contactPerson,
      'phone': effectivePhone,
      'mobile_number': mobileNumber ?? phone,
      'whatsapp_number': whatsappNumber,
      'email': email,
      'gstin': gstin,
      'pan_number': panNumber,
      'address': address,
      'city': city,
      'state': state,
      'pin_code': pinCode,
      'opening_balance': openingBalance,
      'payment_terms': paymentTerms,
      'notes': notes,
      'status': status,
      'balance': balance,
      'is_deleted': isDeleted ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory SupplierModel.fromMap(Map<String, dynamic> map) {
    final phoneVal = map['phone'] as String? ?? map['mobile_number'] as String?;
    final bal = (map['balance'] as num? ?? 0.0).toDouble();
    final openBal = (map['opening_balance'] as num? ?? 0.0).toDouble();
    final totPurch = (map['total_purchases'] as num? ?? 0.0).toDouble();
    final totPaid = (map['total_paid'] as num? ?? 0.0).toDouble();
    final totRet = (map['total_returns'] as num? ?? 0.0).toDouble();

    return SupplierModel(
      id: map['id'] as int?,
      supplierCode: map['supplier_code'] as String?,
      name: map['name'] as String? ?? '',
      companyName: map['company_name'] as String?,
      contactPerson: map['contact_person'] as String?,
      phone: phoneVal,
      mobileNumber: map['mobile_number'] as String? ?? phoneVal,
      whatsappNumber: map['whatsapp_number'] as String?,
      email: map['email'] as String?,
      gstin: map['gstin'] as String? ?? map['gst_number'] as String?,
      panNumber: map['pan_number'] as String?,
      address: map['address'] as String?,
      city: map['city'] as String?,
      state: map['state'] as String?,
      pinCode: map['pin_code'] as String?,
      openingBalance: openBal,
      paymentTerms: map['payment_terms'] as String?,
      notes: map['notes'] as String?,
      status: map['status'] as String? ?? 'active',
      balance: bal,
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      totalPurchases: totPurch,
      totalPaid: totPaid,
      outstandingBalance: map['outstanding_balance'] != null
          ? (map['outstanding_balance'] as num).toDouble()
          : bal,
      totalReturns: totRet,
      lastPurchaseDate: map['last_purchase_date'] as String?,
    );
  }

  SupplierModel copyWith({
    int? id,
    String? supplierCode,
    String? name,
    String? companyName,
    String? contactPerson,
    String? phone,
    String? mobileNumber,
    String? whatsappNumber,
    String? email,
    String? gstin,
    String? panNumber,
    String? address,
    String? city,
    String? state,
    String? pinCode,
    double? openingBalance,
    String? paymentTerms,
    String? notes,
    String? status,
    double? balance,
    bool? isDeleted,
    String? createdAt,
    String? updatedAt,
    double? totalPurchases,
    double? totalPaid,
    double? outstandingBalance,
    double? totalReturns,
    String? lastPurchaseDate,
  }) {
    return SupplierModel(
      id: id ?? this.id,
      supplierCode: supplierCode ?? this.supplierCode,
      name: name ?? this.name,
      companyName: companyName ?? this.companyName,
      contactPerson: contactPerson ?? this.contactPerson,
      phone: phone ?? this.phone,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      whatsappNumber: whatsappNumber ?? this.whatsappNumber,
      email: email ?? this.email,
      gstin: gstin ?? this.gstin,
      panNumber: panNumber ?? this.panNumber,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      pinCode: pinCode ?? this.pinCode,
      openingBalance: openingBalance ?? this.openingBalance,
      paymentTerms: paymentTerms ?? this.paymentTerms,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      balance: balance ?? this.balance,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      totalPurchases: totalPurchases ?? this.totalPurchases,
      totalPaid: totalPaid ?? this.totalPaid,
      outstandingBalance: outstandingBalance ?? this.outstandingBalance,
      totalReturns: totalReturns ?? this.totalReturns,
      lastPurchaseDate: lastPurchaseDate ?? this.lastPurchaseDate,
    );
  }
}
