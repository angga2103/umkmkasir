class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    this.notes,
    required this.totalDebt,
    required this.debtLimit,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final String? notes;
  final int totalDebt;
  final int debtLimit;
  final String createdAt;
  final String updatedAt;

  bool willExceedLimit(int additionalDebt) {
    if (debtLimit <= 0) return false;
    return totalDebt + additionalDebt > debtLimit;
  }

  Customer copyWith({
    String? id,
    String? name,
    String? phone,
    String? address,
    String? notes,
    int? totalDebt,
    int? debtLimit,
    String? createdAt,
    String? updatedAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      notes: notes ?? this.notes,
      totalDebt: totalDebt ?? this.totalDebt,
      debtLimit: debtLimit ?? this.debtLimit,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'notes': notes,
        'totalDebt': totalDebt,
        'debtLimit': debtLimit,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Customer.fromMap(Map<String, dynamic> map) => Customer(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        phone: map['phone']?.toString() ?? '',
        address: map['address']?.toString() ?? '',
        notes: map['notes']?.toString(),
        totalDebt: (map['totalDebt'] as num?)?.round() ?? 0,
        debtLimit: (map['debtLimit'] as num?)?.round() ?? 500000,
        createdAt: map['createdAt']?.toString() ?? '',
        updatedAt: map['updatedAt']?.toString() ?? '',
      );
}
