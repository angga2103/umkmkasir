import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/debt.dart';
import '../database/app_database.dart';

class DebtRepository {
  static const _uuid = Uuid();

  /// Single source of truth: keeps `customers.totalDebt` synchronized with the
  /// exact remaining balance across all unpaid `debts` rows for [customerId].
  static Future<int> recalculateCustomerDebtInTxn(
    DatabaseExecutor txn,
    String customerId,
    String updatedAtIso,
  ) async {
    final sumRows = await txn.rawQuery(
      "SELECT COALESCE(SUM(remainingAmount), 0) AS total FROM debts WHERE customerId = ? AND status != 'paid'",
      [customerId],
    );
    final exactTotal = (sumRows.first['total'] as num?)?.round() ?? 0;
    await txn.update(
      'customers',
      {'totalDebt': exactTotal < 0 ? 0 : exactTotal, 'updatedAt': updatedAtIso},
      where: 'id = ?',
      whereArgs: [customerId],
    );
    return exactTotal;
  }

  Future<DebtRecord?> getDebtByTransactionId(String transactionId) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'debts',
      where: 'transactionId = ?',
      whereArgs: [transactionId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DebtRecord.fromMap(Map<String, dynamic>.from(rows.first));
  }

  Future<List<DebtRecord>> getDebts() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('debts', orderBy: 'createdAt DESC');
    return rows.map(DebtRecord.fromMap).toList();
  }

  Future<List<DebtRecord>> getDebtsByCustomer(String customerId) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'debts',
      where: 'customerId = ?',
      whereArgs: [customerId],
      orderBy: 'createdAt DESC',
    );
    return rows.map(DebtRecord.fromMap).toList();
  }

  Future<int> getTotalActiveDebt() async {
    final db = await AppDatabase.instance;
    final res = await db.rawQuery(
      "SELECT COALESCE(SUM(remainingAmount), 0) AS total FROM debts WHERE status IN ('active', 'overdue')",
    );
    return (res.first['total'] as num?)?.round() ?? 0;
  }

  Future<List<DebtPaymentRecord>> getDebtPayments(String debtId) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'debt_payments',
      where: 'debtId = ?',
      whereArgs: [debtId],
      orderBy: 'date DESC',
    );
    return rows.map(DebtPaymentRecord.fromMap).toList();
  }

  Future<List<DebtPaymentRecord>> getAllDebtPayments({
    String? localDate,
    String? localDatePrefix,
  }) async {
    final db = await AppDatabase.instance;
    final rows = await db.query('debt_payments', orderBy: 'date DESC');
    final all = rows.map(DebtPaymentRecord.fromMap).toList();
    if (localDate == null && localDatePrefix == null) return all;

    return all.where((p) {
      final parsed = DateTime.tryParse(p.date)?.toLocal();
      final dayKey = parsed != null
          ? AppFormatters.localDayKey(parsed)
          : (p.date.length >= 10 ? p.date.substring(0, 10) : p.date);
      if (localDate != null) return dayKey == localDate;
      return dayKey.startsWith(localDatePrefix!);
    }).toList();
  }

  Future<void> checkOverdueDebts() async {
    final db = await AppDatabase.instance;
    final todayKey = AppFormatters.localDayKey(DateTime.now());
    final nowIso = DateTime.now().toIso8601String();

    final rows = await db.query(
      'debts',
      where: "status = 'active' AND dueDate IS NOT NULL AND dueDate != ''",
    );

    for (final row in rows) {
      final debt = DebtRecord.fromMap(Map<String, dynamic>.from(row));
      final dueKey = debt.dueDate!.length >= 10
          ? debt.dueDate!.substring(0, 10)
          : debt.dueDate!;
      if (dueKey.compareTo(todayKey) < 0) {
        await db.update(
          'debts',
          {'status': 'overdue', 'updatedAt': nowIso},
          where: 'id = ?',
          whereArgs: [debt.id],
        );
      }
    }
  }

  Future<DebtRecord> createManualDebt({
    required String customerId,
    required int amount,
    String? dueDate,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Jumlah hutang harus lebih dari 0');
    }
    final db = await AppDatabase.instance;
    final nowIso = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      final custRows = await txn.query(
        'customers',
        where: 'id = ?',
        whereArgs: [customerId],
      );
      if (custRows.isEmpty) {
        throw StateError('Pelanggan tidak ditemukan');
      }
      final customer =
          Customer.fromMap(Map<String, dynamic>.from(custRows.first));

      final debt = DebtRecord(
        id: _uuid.v4().replaceAll('-', '').substring(0, 12),
        customerId: customer.id,
        customerName: customer.name,
        amount: amount,
        paidAmount: 0,
        remainingAmount: amount,
        dueDate: dueDate,
        status: DebtStatus.active,
        notes: notes,
        createdAt: nowIso,
        updatedAt: nowIso,
      );

      await txn.insert('debts', debt.toMap());
      await recalculateCustomerDebtInTxn(txn, customer.id, nowIso);
      return debt;
    });
  }

  Future<void> payDebt({
    required String debtId,
    required int amount,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Jumlah bayar harus lebih dari 0');
    }
    final db = await AppDatabase.instance;
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final debtRows =
          await txn.query('debts', where: 'id = ?', whereArgs: [debtId]);
      if (debtRows.isEmpty) {
        throw StateError('Data hutang tidak ditemukan');
      }
      final debt = DebtRecord.fromMap(Map<String, dynamic>.from(debtRows.first));
      if (amount > debt.remainingAmount) {
        throw StateError('Pembayaran melebihi sisa hutang');
      }

      final payment = DebtPaymentRecord(
        id: _uuid.v4(),
        debtId: debt.id,
        customerId: debt.customerId,
        amount: amount,
        date: nowIso,
        notes: notes,
        createdAt: nowIso,
      );
      await txn.insert('debt_payments', payment.toMap());

      final newPaid = debt.paidAmount + amount;
      final newRemaining = (debt.amount - newPaid).clamp(0, debt.amount);
      final newStatus = newRemaining <= 0 ? 'paid' : debt.status.code;

      await txn.update(
        'debts',
        {
          'paidAmount': newPaid,
          'remainingAmount': newRemaining,
          'status': newStatus,
          'updatedAt': nowIso,
        },
        where: 'id = ?',
        whereArgs: [debt.id],
      );

      await recalculateCustomerDebtInTxn(txn, debt.customerId, nowIso);
    });
  }
}
