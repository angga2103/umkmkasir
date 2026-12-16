import 'package:uuid/uuid.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/operational_cost.dart';
import '../database/app_database.dart';

class ReportRepository {
  static const _uuid = Uuid();

  Future<List<OperationalCost>> getCosts({String? localDatePrefix}) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'operational_costs',
      where: localDatePrefix != null ? 'localDate LIKE ?' : null,
      whereArgs: localDatePrefix != null ? ['$localDatePrefix%'] : null,
      orderBy: 'date DESC',
    );
    return rows.map(OperationalCost.fromMap).toList();
  }

  Future<OperationalCost> addCost({
    required String description,
    required int amount,
  }) async {
    final cleanDesc = description.trim();
    if (cleanDesc.isEmpty || amount <= 0) {
      throw ArgumentError('Deskripsi dan jumlah biaya harus valid');
    }
    final db = await AppDatabase.instance;
    final nowDt = DateTime.now();
    final cost = OperationalCost(
      id: _uuid.v4(),
      date: nowDt.toIso8601String(),
      localDate: AppFormatters.localDayKey(nowDt),
      description: cleanDesc,
      amount: amount,
      createdAt: nowDt.toIso8601String(),
    );
    await db.insert('operational_costs', cost.toMap());
    return cost;
  }

  Future<void> deleteCost(String id) async {
    final db = await AppDatabase.instance;
    await db.delete('operational_costs', where: 'id = ?', whereArgs: [id]);
  }
}
