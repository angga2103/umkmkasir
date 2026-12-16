import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/consignment.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import '../../domain/services/consignment_calculator.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import 'transaction_repository.dart';

class ConsignmentRepository {
  ConsignmentRepository({
    required this.productRepository,
    required this.transactionRepository,
  });

  final ProductRepository productRepository;
  final TransactionRepository transactionRepository;
  static const _uuid = Uuid();

  Future<List<SupplierReport>> getUnsettledSupplierReports() async {
    final db = await AppDatabase.instance;
    final productsFuture = productRepository.getProducts();
    final txFuture = transactionRepository.getTransactions();
    final settledFuture = db.query('consignment_settled_items');

    final List<Product> products = await productsFuture;
    final List<TransactionRecord> transactions = await txFuture;
    final List<Map<String, Object?>> settledRows = await settledFuture;

    final settledKeys = <String>{
      for (final row in settledRows)
        '${row['txId']}::${row['productId']}',
    };

    return ConsignmentCalculator.buildSupplierReports(
      consignmentProducts: products,
      transactions: transactions,
      settledKeys: settledKeys,
    );
  }

  Future<List<ConsignmentSettlement>> getSettlements() async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'consignment_settlements',
      orderBy: 'createdAt DESC',
    );
    return rows.map(ConsignmentSettlement.fromMap).toList();
  }

  Future<ConsignmentSettlement> createSettlement(
    SupplierReport report,
    String period,
  ) async {
    final db = await AppDatabase.instance;
    final nowIso = DateTime.now().toIso8601String();
    final settlement = ConsignmentSettlement(
      id: _uuid.v4(),
      supplierName: report.supplierName,
      supplierPhone: report.supplierPhone,
      period: period,
      totalSold: report.totalSold,
      totalRevenue: report.totalRevenue,
      supplierShare: report.totalSupplierShare,
      storeShare: report.totalStoreShare,
      status: 'unpaid',
      createdAt: nowIso,
    );

    await db.transaction((txn) async {
      await txn.insert('consignment_settlements', settlement.toMap());
      for (final key in report.settledKeys) {
        await txn.insert(
          'consignment_settled_items',
          {
            'txId': key.txId,
            'productId': key.productId,
            'settlementId': settlement.id,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });

    return settlement;
  }

  Future<void> markSettlementPaid(String settlementId) async {
    final db = await AppDatabase.instance;
    await db.update(
      'consignment_settlements',
      {'status': 'paid', 'paidAt': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [settlementId],
    );
  }
}
