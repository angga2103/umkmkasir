import 'package:uuid/uuid.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/cash_entry.dart';
import '../../domain/models/operational_cost.dart';
import '../database/app_database.dart';

class ReportRepository {
  static const _uuid = Uuid();

  Future<List<CashEntry>> getCashEntries({
    String? localDate,
    String? localDatePrefix,
    CashEntryType? type,
  }) async {
    final db = await AppDatabase.instance;
    final clauses = <String>[];
    final args = <Object?>[];

    if (localDate != null) {
      clauses.add('localDate = ?');
      args.add(localDate);
    } else if (localDatePrefix != null) {
      clauses.add('localDate LIKE ?');
      args.add('$localDatePrefix%');
    }

    if (type != null) {
      clauses.add('type = ?');
      args.add(type.code);
    }

    final rows = await db.query(
      'cash_entries',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'date DESC, createdAt DESC',
    );
    return rows.map(CashEntry.fromMap).toList();
  }

  Future<CashEntry> addCashEntry({
    required CashEntryType type,
    required String category,
    required String description,
    required int amount,
    CashPaymentChannel paymentChannel = CashPaymentChannel.cash,
    bool affectsProfit = true,
    String? referenceNo,
    String recordedBy = '',
    String? notes,
    DateTime? entryDate,
  }) async {
    final cleanDesc = description.trim();
    final cleanCat = category.trim();
    if (cleanDesc.isEmpty || cleanCat.isEmpty || amount <= 0) {
      throw ArgumentError('Kategori, deskripsi, dan nominal kas harus valid');
    }
    final db = await AppDatabase.instance;
    final nowDt = entryDate ?? DateTime.now();
    final nowIso = DateTime.now().toIso8601String();
    final entry = CashEntry(
      id: _uuid.v4(),
      date: nowDt.toIso8601String(),
      localDate: AppFormatters.localDayKey(nowDt),
      type: type,
      category: cleanCat,
      description: cleanDesc,
      amount: amount,
      paymentChannel: paymentChannel,
      affectsProfit: affectsProfit,
      referenceNo: (referenceNo?.trim().isNotEmpty ?? false)
          ? referenceNo!.trim()
          : null,
      recordedBy: recordedBy.trim(),
      notes: (notes?.trim().isNotEmpty ?? false) ? notes!.trim() : null,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    await db.insert('cash_entries', entry.toMap());
    return entry;
  }

  Future<void> updateCashEntry(CashEntry entry) async {
    if (entry.description.trim().isEmpty || entry.amount <= 0) {
      throw ArgumentError('Deskripsi dan nominal kas harus valid');
    }
    final db = await AppDatabase.instance;
    final updated = CashEntry(
      id: entry.id,
      date: entry.date,
      localDate: entry.localDate,
      type: entry.type,
      category: entry.category.trim(),
      description: entry.description.trim(),
      amount: entry.amount,
      paymentChannel: entry.paymentChannel,
      affectsProfit: entry.affectsProfit,
      referenceNo: (entry.referenceNo?.trim().isNotEmpty ?? false)
          ? entry.referenceNo!.trim()
          : null,
      recordedBy: entry.recordedBy.trim(),
      notes: (entry.notes?.trim().isNotEmpty ?? false)
          ? entry.notes!.trim()
          : null,
      createdAt: entry.createdAt,
      updatedAt: DateTime.now().toIso8601String(),
    );
    await db.update(
      'cash_entries',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  Future<void> deleteCashEntry(String id) async {
    final db = await AppDatabase.instance;
    await db.transaction((txn) async {
      await txn.delete('cash_entries', where: 'id = ?', whereArgs: [id]);
      await txn.delete('operational_costs', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Backward-compatible wrapper reading operating expense entries.
  Future<List<OperationalCost>> getCosts({String? localDatePrefix}) async {
    final entries = await getCashEntries(
      localDatePrefix: localDatePrefix,
      type: CashEntryType.expense,
    );
    return entries
        .map(
          (e) => OperationalCost(
            id: e.id,
            date: e.date,
            localDate: e.localDate,
            description: e.description,
            amount: e.amount,
            createdAt: e.createdAt,
          ),
        )
        .toList();
  }

  Future<OperationalCost> addCost({
    required String description,
    required int amount,
    String recordedBy = '',
  }) async {
    final entry = await addCashEntry(
      type: CashEntryType.expense,
      category: 'Operasional Toko',
      description: description,
      amount: amount,
      paymentChannel: CashPaymentChannel.cash,
      affectsProfit: true,
      recordedBy: recordedBy,
    );
    return OperationalCost(
      id: entry.id,
      date: entry.date,
      localDate: entry.localDate,
      description: entry.description,
      amount: entry.amount,
      createdAt: entry.createdAt,
    );
  }

  Future<void> deleteCost(String id) => deleteCashEntry(id);
}
