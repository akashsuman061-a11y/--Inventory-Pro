class UserModel {
  final int? id;
  final String name;
  final String email;
  final String? passwordHash;
  final String? salt;
  final int roleId;
  final String? roleName;
  final String? phone;
  final String status;
  final String createdAt;
  final String updatedAt;

  UserModel({
    this.id,
    required this.name,
    required this.email,
    this.passwordHash,
    this.salt,
    required this.roleId,
    this.roleName,
    this.phone,
    this.status = 'active',
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isAdmin => roleId == 1 || roleName == 'Admin';
  bool get isManager => roleId == 2 || roleName == 'Manager';
  bool get isStaff => roleId == 3 || roleName == 'Staff';

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'email': email,
      if (passwordHash != null) 'password_hash': passwordHash,
      if (salt != null) 'salt': salt,
      'role_id': roleId,
      'phone': phone,
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? '',
      email: map['email'] as String? ?? '',
      passwordHash: map['password_hash'] as String?,
      salt: map['salt'] as String?,
      roleId: map['role_id'] as int? ?? 3,
      roleName: map['role_name'] as String?,
      phone: map['phone'] as String?,
      status: map['status'] as String? ?? 'active',
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}
