enum UserRole {
  admin('admin', 'Admin / Pemilik'),
  employee('employee', 'Karyawan / Kasir');

  const UserRole(this.code, this.label);
  final String code;
  final String label;

  static UserRole fromCode(String? code) {
    return code == 'employee' ? UserRole.employee : UserRole.admin;
  }

  bool get canBackupRestore => this == UserRole.admin;
  bool get canManageSecurity => this == UserRole.admin;
}

class UserAccount {
  const UserAccount({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.passwordHash,
    required this.passwordSalt,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String username;
  final String displayName;
  final UserRole role;
  final String passwordHash;
  final String passwordSalt;
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  bool get hasPasswordConfigured =>
      passwordHash.isNotEmpty && passwordSalt.isNotEmpty;

  UserAccount copyWith({
    String? id,
    String? username,
    String? displayName,
    UserRole? role,
    String? passwordHash,
    String? passwordSalt,
    bool? isActive,
    String? createdAt,
    String? updatedAt,
  }) {
    return UserAccount(
      id: id ?? this.id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'role': role.code,
        'passwordHash': passwordHash,
        'passwordSalt': passwordSalt,
        'isActive': isActive ? 1 : 0,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory UserAccount.fromMap(Map<String, dynamic> map) {
    return UserAccount(
      id: map['id']?.toString() ?? '',
      username: map['username']?.toString() ?? '',
      displayName: map['displayName']?.toString() ?? '',
      role: UserRole.fromCode(map['role']?.toString()),
      passwordHash: map['passwordHash']?.toString() ?? '',
      passwordSalt: map['passwordSalt']?.toString() ?? '',
      isActive: map['isActive'] == 1 || map['isActive'] == true,
      createdAt: map['createdAt']?.toString() ?? '',
      updatedAt: map['updatedAt']?.toString() ?? '',
    );
  }
}
