import 'operational_cost.dart';

enum CashEntryType {
  income('INCOME', 'Pemasukan Kas'),
  expense('EXPENSE', 'Pengeluaran Kas');

  const CashEntryType(this.code, this.label);
  final String code;
  final String label;

  bool get isIncome => this == CashEntryType.income;
  bool get isExpense => this == CashEntryType.expense;

  static CashEntryType fromCode(String? code) {
    return code?.toUpperCase() == 'INCOME'
        ? CashEntryType.income
        : CashEntryType.expense;
  }
}

enum CashPaymentChannel {
  cash('CASH', 'Kas Tunai (Laci)'),
  transfer('TRANSFER', 'Bank / QRIS / E-Wallet');

  const CashPaymentChannel(this.code, this.label);
  final String code;
  final String label;

  static CashPaymentChannel fromCode(String? code) {
    return code?.toUpperCase() == 'TRANSFER'
        ? CashPaymentChannel.transfer
        : CashPaymentChannel.cash;
  }
}

class CashCategoryOption {
  const CashCategoryOption({
    required this.name,
    required this.affectsProfitDefault,
  });

  final String name;
  final bool affectsProfitDefault;
}

class CashCategories {
  CashCategories._();

  static const List<CashCategoryOption> incomeOptions = [
    CashCategoryOption(name: 'Modal / Buka Kas', affectsProfitDefault: false),
    CashCategoryOption(name: 'Setor Modal Pemilik', affectsProfitDefault: false),
    CashCategoryOption(name: 'Pendapatan Jasa / Ongkir', affectsProfitDefault: true),
    CashCategoryOption(name: 'Komisi / Pemasukan Lain', affectsProfitDefault: true),
  ];

  static const List<CashCategoryOption> expenseOptions = [
    CashCategoryOption(name: 'Operasional Toko', affectsProfitDefault: true),
    CashCategoryOption(name: 'Belanja Stok / Bahan', affectsProfitDefault: true),
    CashCategoryOption(name: 'Gaji / Upah Karyawan', affectsProfitDefault: true),
    CashCategoryOption(name: 'Sewa & Perawatan', affectsProfitDefault: true),
    CashCategoryOption(name: 'Tarik Kas / Prive', affectsProfitDefault: false),
    CashCategoryOption(name: 'Biaya Lainnya', affectsProfitDefault: true),
  ];

  static List<CashCategoryOption> forType(CashEntryType type) =>
      type == CashEntryType.income ? incomeOptions : expenseOptions;
}

class CashEntry {
  const CashEntry({
    required this.id,
    required this.date,
    required this.localDate,
    required this.type,
    required this.category,
    required this.description,
    required this.amount,
    this.paymentChannel = CashPaymentChannel.cash,
    this.affectsProfit = true,
    this.referenceNo,
    this.recordedBy = '',
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String date;
  final String localDate;
  final CashEntryType type;
  final String category;
  final String description;
  final int amount;
  final CashPaymentChannel paymentChannel;

  /// True for operating expenses / extra business income that affect Laba Bersih.
  /// False for capital injections (Modal Laci) or owner withdrawals (Prive).
  final bool affectsProfit;
  final String? referenceNo;
  final String recordedBy;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  bool get isIncome => type.isIncome;
  bool get isExpense => type.isExpense;

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date,
        'localDate': localDate,
        'type': type.code,
        'category': category,
        'description': description,
        'amount': amount,
        'paymentChannel': paymentChannel.code,
        'affectsProfit': affectsProfit ? 1 : 0,
        'referenceNo': referenceNo,
        'recordedBy': recordedBy,
        'notes': notes,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory CashEntry.fromMap(Map<String, dynamic> map) {
    final rawDate = map['date']?.toString() ?? '';
    final parsed = DateTime.tryParse(rawDate)?.toLocal();
    final fallbackLocalDate = parsed != null
        ? '${parsed.year.toString().padLeft(4, '0')}-'
            '${parsed.month.toString().padLeft(2, '0')}-'
            '${parsed.day.toString().padLeft(2, '0')}'
        : (rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate);

    final rawAffects = map['affectsProfit'];
    final affectsProfit = rawAffects == null
        ? true
        : (rawAffects is bool ? rawAffects : (rawAffects as num).toInt() != 0);

    return CashEntry(
      id: map['id']?.toString() ?? '',
      date: rawDate,
      localDate: map['localDate']?.toString() ?? fallbackLocalDate,
      type: CashEntryType.fromCode(map['type']?.toString()),
      category: (map['category']?.toString().trim().isNotEmpty ?? false)
          ? map['category'].toString().trim()
          : 'Biaya Operasional',
      description: map['description']?.toString() ?? '',
      amount: (map['amount'] as num?)?.round() ?? 0,
      paymentChannel:
          CashPaymentChannel.fromCode(map['paymentChannel']?.toString()),
      affectsProfit: affectsProfit,
      referenceNo: map['referenceNo']?.toString(),
      recordedBy: map['recordedBy']?.toString() ?? '',
      notes: map['notes']?.toString(),
      createdAt: map['createdAt']?.toString() ?? rawDate,
      updatedAt: map['updatedAt']?.toString() ?? rawDate,
    );
  }

  factory CashEntry.fromOperationalCost(OperationalCost cost) {
    return CashEntry(
      id: cost.id,
      date: cost.date,
      localDate: cost.localDate,
      type: CashEntryType.expense,
      category: 'Biaya Operasional',
      description: cost.description,
      amount: cost.amount,
      paymentChannel: CashPaymentChannel.cash,
      affectsProfit: true,
      recordedBy: 'Migrasi',
      createdAt: cost.createdAt,
      updatedAt: cost.createdAt,
    );
  }
}
