import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/customer.dart';
import '../database/app_database.dart';

class CustomerRepository {
  static const _uuid = Uuid();

  Future<List<Customer>> getCustomers() async {
    final db = await AppDatabase.instance;
    final rows = await db.rawQuery('''
      SELECT c.*,
        COALESCE((
          SELECT SUM(d.remainingAmount)
          FROM debts d
          WHERE d.customerId = c.id AND d.status != 'paid'
        ), 0) AS syncedTotalDebt
      FROM customers c
      ORDER BY c.name COLLATE NOCASE ASC
    ''');
    return rows.map((row) {
      final copy = Map<String, dynamic>.from(row);
      copy['totalDebt'] = (copy['syncedTotalDebt'] as num?)?.round() ?? 0;
      return Customer.fromMap(copy);
    }).toList();
  }

  Future<Customer?> getCustomer(String id) async {
    final db = await AppDatabase.instance;
    final rows = await db.rawQuery('''
      SELECT c.*,
        COALESCE((
          SELECT SUM(d.remainingAmount)
          FROM debts d
          WHERE d.customerId = c.id AND d.status != 'paid'
        ), 0) AS syncedTotalDebt
      FROM customers c
      WHERE c.id = ?
      LIMIT 1
    ''', [id]);
    if (rows.isEmpty) return null;
    final copy = Map<String, dynamic>.from(rows.first);
    copy['totalDebt'] = (copy['syncedTotalDebt'] as num?)?.round() ?? 0;
    return Customer.fromMap(copy);
  }

  Future<Customer> saveCustomer(Customer customer) async {
    final db = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    final isNew = customer.id.isEmpty;
    final toSave = customer.copyWith(
      id: isNew ? _uuid.v4() : customer.id,
      createdAt:
          isNew || customer.createdAt.isEmpty ? now : customer.createdAt,
      updatedAt: now,
    );
    await db.insert(
      'customers',
      toSave.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return toSave;
  }

  /// Prevents deleting a customer with active unpaid debt, and cleans up paid
  /// historical debt records so no orphaned debts remain.
  Future<void> deleteCustomer(String id) async {
    final db = await AppDatabase.instance;
    await db.transaction((txn) async {
      final activeDebts = await txn.query(
        'debts',
        where: "customerId = ? AND status != 'paid' AND remainingAmount > 0",
        whereArgs: [id],
      );
      if (activeDebts.isNotEmpty) {
        throw StateError(
          'Pelanggan masih memiliki hutang aktif. Lunasi hutang terlebih dahulu.',
        );
      }
      await txn.delete('debts', where: 'customerId = ?', whereArgs: [id]);
      await txn.delete('customers', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> seedDefaultCustomersIfEmpty() async {
    final db = await AppDatabase.instance;
    final existing = await db.query('customers', limit: 1);
    if (existing.isNotEmpty) return;

    final now = DateTime.now().toIso8601String();
    final samples = [
      ('Pak Budi Santoso', '081234567890', 'Jl. Mawar No. 5', 'Pelanggan setia', 0, 300000),
      ('Bu Sari Dewi', '082345678901', 'Jl. Melati No. 12', '', 0, 500000),
      ('Mas Agus', '083456789012', 'Gang Kenanga No. 3', 'Bayar tiap minggu', 0, 200000),
      ('Mbak Rina', '085678901234', 'Jl. Cempaka No. 8', '', 0, 250000),
      ('Pak Hendra', '087890123456', 'Komplek Perumahan Blok C No.7', 'Grosir rokok', 0, 1000000),
    ];

    await db.transaction((txn) async {
      for (final c in samples) {
        await txn.insert(
          'customers',
          Customer(
            id: _uuid.v4(),
            name: c.$1,
            phone: c.$2,
            address: c.$3,
            notes: c.$4,
            totalDebt: c.$5,
            debtLimit: c.$6,
            createdAt: now,
            updatedAt: now,
          ).toMap(),
        );
      }
    });
  }
}
