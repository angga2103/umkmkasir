import 'package:sqflite/sqflite.dart';

import '../../domain/models/app_settings.dart';
import '../database/app_database.dart';

class SettingsRepository {
  Future<AppSettings> getSettings() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('settings');
    final map = <String, String>{};
    for (final row in rows) {
      map[row['key'].toString()] = row['value'].toString();
    }
    return AppSettings.fromSettingsMap(map);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await AppDatabase.instance;
    final map = settings.toSettingsMap();
    await db.transaction((txn) async {
      for (final entry in map.entries) {
        await txn.insert(
          'settings',
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> initDefaultsIfEmpty() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('settings', limit: 1);
    if (rows.isNotEmpty) return;
    await saveSettings(const AppSettings());
  }
}
