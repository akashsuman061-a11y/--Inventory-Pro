import 'dart:convert';

class ExpenseCategoryModel {
  final int? id;
  final String name;
  final String? description;
  final String createdAt;

  ExpenseCategoryModel({
    this.id,
    required this.name,
    this.description,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'description': description,
      'created_at': createdAt,
    };
  }

  factory ExpenseCategoryModel.fromMap(Map<String, dynamic> map) {
    return ExpenseCategoryModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      description: map['description'] as String?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}

class ExpenseModel {
  final int? id;
  final int categoryId;
  final String? categoryName;
  final String title;
  final double amount;
  final String expenseDate;
  final String paymentMethod;
  final String paymentStatus;
  final String? payeeName;
  final String? invoiceNumber;
  final String? description;
  final int createdBy;
  final String? createdByName;
  final String createdAt;
  final String updatedAt;

  ExpenseModel({
    this.id,
    required this.categoryId,
    this.categoryName,
    required this.title,
    required this.amount,
    required this.expenseDate,
    required this.paymentMethod,
    this.paymentStatus = 'Paid',
    this.payeeName,
    this.invoiceNumber,
    this.description,
    required this.createdBy,
    this.createdByName,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    final metaMap = {
      'title': title,
      'payee': payeeName,
      'invoice': invoiceNumber,
      'status': paymentStatus,
      'notes': description,
    };
    return {
      if (id != null) 'id': id,
      'category_id': categoryId,
      'amount': amount,
      'expense_date': expenseDate,
      'payment_method': paymentMethod,
      'description': jsonEncode(metaMap),
      'created_by': createdBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory ExpenseModel.fromMap(Map<String, dynamic> map) {
    final rawDesc = map['description'] as String? ?? '';
    String title = '';
    String? payeeName;
    String? invoiceNumber;
    String paymentStatus = 'Paid';
    String? description = rawDesc;

    if (rawDesc.startsWith('{') && rawDesc.endsWith('}')) {
      try {
        final decoded = jsonDecode(rawDesc) as Map<String, dynamic>;
        title = (decoded['title'] as String?) ?? '';
        payeeName = decoded['payee'] as String?;
        invoiceNumber = decoded['invoice'] as String?;
        paymentStatus = (decoded['status'] as String?) ?? 'Paid';
        description = decoded['notes'] as String?;
      } catch (_) {}
    } else {
      title = rawDesc.isNotEmpty ? rawDesc : (map['category_name'] as String? ?? 'General Expense');
    }

    return ExpenseModel(
      id: map['id'] as int?,
      categoryId: map['category_id'] as int? ?? 1,
      categoryName: map['category_name'] as String?,
      title: title.isNotEmpty ? title : (map['category_name'] as String? ?? 'Expense'),
      amount: (map['amount'] as num? ?? 0.0).toDouble(),
      expenseDate: map['expense_date'] as String? ?? '',
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      paymentStatus: (paymentStatus.isNotEmpty) ? paymentStatus : 'Paid',
      payeeName: payeeName,
      invoiceNumber: invoiceNumber,
      description: description,
      createdBy: map['created_by'] as int? ?? 1,
      createdByName: map['created_by_name'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
