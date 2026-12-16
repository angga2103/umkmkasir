enum DebtStatus {
  active('active'),
  paid('paid'),
  overdue('overdue');

  const DebtStatus(this.code);
  final String code;

  static DebtStatus fromCode(String? code) {
    return DebtStatus.values.firstWhere(
      (e) => e.code == code,
      orElse: () => DebtStatus.active,
    );
  }

  String get label {
    switch (this) {
      case DebtStatus.active:
        return 'Aktif';
      case DebtStatus.paid:
        return 'Lunas';
      case DebtStatus.overdue:
        return 'Jatuh Tempo';
    }
  }
}

class DebtRecord {
  const DebtRecord({
    required this.id,
    required this.customerId,
    required this.customerName,
    this.transactionId,
    required this.amount,
    required this.paidAmount,
    required this.remainingAmount,
    this.dueDate,
    required this.status,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String customerId;
  final String customerName;
  final String? transactionId;
  final int amount;
  final int paidAmount;
  final int remainingAmount;
  final String? dueDate;
  final DebtStatus status;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  bool get isActive => status == DebtStatus.active || status == DebtStatus.overdue;

  Map<String, dynamic> toMap() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'transactionId': transactionId,
        'amount': amount,
        'paidAmount': paidAmount,
        'remainingAmount': remainingAmount,
        'dueDate': dueDate,
        'status': status.code,
        'notes': notes,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory DebtRecord.fromMap(Map<String, dynamic> map) => DebtRecord(
        id: map['id']?.toString() ?? '',
        customerId: map['customerId']?.toString() ?? '',
        customerName: map['customerName']?.toString() ?? '',
        transactionId: map['transactionId']?.toString(),
        amount: (map['amount'] as num?)?.round() ?? 0,
        paidAmount: (map['paidAmount'] as num?)?.round() ?? 0,
        remainingAmount: (map['remainingAmount'] as num?)?.round() ?? 0,
        dueDate: map['dueDate']?.toString(),
        status: DebtStatus.fromCode(map['status']?.toString()),
        notes: map['notes']?.toString(),
        createdAt: map['createdAt']?.toString() ?? '',
        updatedAt: map['updatedAt']?.toString() ?? '',
      );
}

class DebtPaymentRecord {
  const DebtPaymentRecord({
    required this.id,
    required this.debtId,
    required this.customerId,
    required this.amount,
    required this.date,
    this.notes,
    required this.createdAt,
  });

  final String id;
  final String debtId;
  final String customerId;
  final int amount;
  final String date;
  final String? notes;
  final String createdAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'debtId': debtId,
        'customerId': customerId,
        'amount': amount,
        'date': date,
        'notes': notes,
        'createdAt': createdAt,
      };

  factory DebtPaymentRecord.fromMap(Map<String, dynamic> map) =>
      DebtPaymentRecord(
        id: map['id']?.toString() ?? '',
        debtId: map['debtId']?.toString() ?? '',
        customerId: map['customerId']?.toString() ?? '',
        amount: (map['amount'] as num?)?.round() ?? 0,
        date: map['date']?.toString() ?? '',
        notes: map['notes']?.toString(),
        createdAt: map['createdAt']?.toString() ?? '',
      );
}
