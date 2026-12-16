class SupplierProductReport {
  const SupplierProductReport({
    required this.productId,
    required this.productName,
    required this.qtySold,
    required this.revenue,
    required this.supplierShare,
    required this.storeShare,
    required this.transactionIds,
  });

  final String productId;
  final String productName;
  final int qtySold;
  final int revenue;
  final int supplierShare;
  final int storeShare;
  final List<String> transactionIds;
}

class SupplierReport {
  const SupplierReport({
    required this.supplierName,
    required this.supplierPhone,
    required this.products,
    required this.totalSold,
    required this.totalRevenue,
    required this.totalSupplierShare,
    required this.totalStoreShare,
  });

  final String supplierName;
  final String supplierPhone;
  final List<SupplierProductReport> products;
  final int totalSold;
  final int totalRevenue;
  final int totalSupplierShare;
  final int totalStoreShare;

  List<({String txId, String productId})> get settledKeys {
    final keys = <({String txId, String productId})>[];
    for (final p in products) {
      for (final txId in p.transactionIds) {
        keys.add((txId: txId, productId: p.productId));
      }
    }
    return keys;
  }
}

class ConsignmentSettlement {
  const ConsignmentSettlement({
    required this.id,
    required this.supplierName,
    required this.supplierPhone,
    required this.period,
    required this.totalSold,
    required this.totalRevenue,
    required this.supplierShare,
    required this.storeShare,
    required this.status,
    this.paidAt,
    required this.createdAt,
  });

  final String id;
  final String supplierName;
  final String supplierPhone;
  final String period;
  final int totalSold;
  final int totalRevenue;
  final int supplierShare;
  final int storeShare;
  final String status; // 'unpaid' | 'paid'
  final String? paidAt;
  final String createdAt;

  bool get isPaid => status == 'paid';

  Map<String, dynamic> toMap() => {
        'id': id,
        'supplierName': supplierName,
        'supplierPhone': supplierPhone,
        'period': period,
        'totalSold': totalSold,
        'totalRevenue': totalRevenue,
        'supplierShare': supplierShare,
        'storeShare': storeShare,
        'status': status,
        'paidAt': paidAt,
        'createdAt': createdAt,
      };

  factory ConsignmentSettlement.fromMap(Map<String, dynamic> map) =>
      ConsignmentSettlement(
        id: map['id']?.toString() ?? '',
        supplierName: map['supplierName']?.toString() ?? '',
        supplierPhone: map['supplierPhone']?.toString() ?? '',
        period: map['period']?.toString() ?? '',
        totalSold: (map['totalSold'] as num?)?.round() ?? 0,
        totalRevenue: (map['totalRevenue'] as num?)?.round() ?? 0,
        supplierShare: (map['supplierShare'] as num?)?.round() ?? 0,
        storeShare: (map['storeShare'] as num?)?.round() ?? 0,
        status: map['status']?.toString() ?? 'unpaid',
        paidAt: map['paidAt']?.toString(),
        createdAt: map['createdAt']?.toString() ?? '',
      );
}
