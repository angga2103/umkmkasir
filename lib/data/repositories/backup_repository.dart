import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/config/app_developer_config.dart';
import '../../core/utils/formatters.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/cash_entry.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/debt.dart';
import '../../domain/models/operational_cost.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/user_account.dart';
import '../../services/security/backup_crypto_service.dart';
import '../database/app_database.dart';
import 'auth_repository.dart';
import 'debt_repository.dart';

class RestoreSummary {
  const RestoreSummary({
    required this.productsCount,
    required this.customersCount,
    required this.transactionsCount,
    required this.debtsCount,
    required this.preRestoreSnapshotPath,
  });

  final int productsCount;
  final int customersCount;
  final int transactionsCount;
  final int debtsCount;
  final String preRestoreSnapshotPath;
}

class BackupRepository {
  BackupRepository({AuthRepository? authRepo})
      : _authRepo = authRepo ?? AuthRepository();

  final AuthRepository _authRepo;

  Future<String> buildDatabaseSnapshotJson() async {
    final db = await AppDatabase.instance;
    final products = await db.query('products');
    final categories = await db.query('categories');
    final customers = await db.query('customers');
    final transactions = await db.query('transactions');
    final transactionItems = await db.query('transaction_items');
    final debts = await db.query('debts');
    final debtPayments = await db.query('debt_payments');
    final operationalCosts = await db.query('operational_costs');
    final cashEntries = await db.query('cash_entries');
    final consignmentSettlements = await db.query('consignment_settlements');
    final consignmentSettledItems = await db.query('consignment_settled_items');
    final settings = await db.query(
      'settings',
      where: 'key != ?',
      whereArgs: [AuthRepository.activeUserKey],
    );

    final itemsByTx = <String, List<Map<String, Object?>>>{};
    for (final item in transactionItems) {
      final txId = item['transactionId']?.toString() ?? '';
      itemsByTx.putIfAbsent(txId, () => []).add(item);
    }

    final enrichedTransactions = transactions.map((tx) {
      final copy = Map<String, Object?>.from(tx);
      copy['items'] = itemsByTx[tx['id']?.toString() ?? ''] ?? const [];
      return copy;
    }).toList();

    final payload = {
      'version': '4.0-kbackup',
      'appName': AppDeveloperConfig.appName,
      'appVersion': AppDeveloperConfig.appVersion,
      'dbVersion': AppDatabase.dbVersion,
      'timestamp': DateTime.now().toIso8601String(),
      'data': {
        'products': products,
        'categories': categories,
        'customers': customers,
        'transactions': enrichedTransactions,
        'debts': debts,
        'debtPayments': debtPayments,
        'operationalCosts': operationalCosts,
        'cashEntries': cashEntries,
        'consignmentSettlements': consignmentSettlements,
        'consignmentSettledItems': consignmentSettledItems,
        'settings': settings,
      },
    };

    return jsonEncode(payload);
  }

  /// Creates an AES-256-GCM encrypted `.kbackup` file. Restricted to Admin role.
  Future<File> exportEncryptedBackup({
    required UserAccount actor,
    required String passphrase,
  }) async {
    if (!actor.role.canBackupRestore) {
      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'BACKUP_DENIED',
        details: 'Karyawan mencoba membuat file backup tanpa otorisasi.',
        success: false,
      );
      throw StateError('Akses ditolak: hanya Admin yang dapat membuat backup.');
    }

    final plainJson = await buildDatabaseSnapshotJson();
    final encryptedBytes = await BackupCryptoService.encryptBackup(
      plainJson: plainJson,
      passphrase: passphrase,
      appVersion: AppDeveloperConfig.appVersion,
      dbVersion: AppDatabase.dbVersion,
      createdBy: actor.username,
    );

    final now = DateTime.now();
    final stamp = '${AppFormatters.localDayKey(now).replaceAll('-', '')}'
        '_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'kasir_umkm_$stamp.kbackup'));
    await file.writeAsBytes(encryptedBytes, flush: true);

    await _authRepo.logAudit(
      actorName: actor.displayName,
      actorRole: actor.role.code,
      action: 'BACKUP_ENCRYPTED',
      details: 'Backup terenkripsi dibuat: ${p.basename(file.path)}',
      success: true,
    );

    return file;
  }

  /// Restores an encrypted `.kbackup` file safely:
  /// 1. Validates Admin role
  /// 2. Inspects header & checks DB compatibility
  /// 3. Decrypts + verifies AES-256-GCM authentication tag
  /// 4. Saves pre-restore safety snapshot before touching live DB
  /// 5. Executes atomic SQLite transaction restore & verifies integrity
  Future<RestoreSummary> restoreEncryptedBackup({
    required UserAccount actor,
    required Uint8List fileBytes,
    required String passphrase,
  }) async {
    if (!actor.role.canBackupRestore) {
      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'RESTORE_DENIED',
        details: 'Karyawan mencoba melakukan restore tanpa otorisasi.',
        success: false,
      );
      throw StateError('Akses ditolak: hanya Admin yang dapat melakukan restore.');
    }

    try {
      final decrypted = await BackupCryptoService.decryptBackup(
        fileBytes: fileBytes,
        passphrase: passphrase,
        maxSupportedDbVersion: AppDatabase.dbVersion,
      );

      final snapshotPath = await _createPreRestoreSnapshot(
        actor: actor,
        passphrase: passphrase,
      );

      final summary = await _applyValidatedJsonRestore(
        decrypted.payloadJson,
        preRestoreSnapshotPath: snapshotPath,
      );

      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'RESTORE_ENCRYPTED',
        details:
            'Restore berhasil (${summary.transactionsCount} tx, ${summary.productsCount} produk).',
        success: true,
      );
      return summary;
    } catch (e) {
      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'RESTORE_FAILED',
        details: 'Gagal restore terenkripsi: $e',
        success: false,
      );
      rethrow;
    }
  }

  /// Backward-compatible legacy JSON import, restricted to Admin only.
  Future<RestoreSummary> restoreLegacyJsonBackup({
    required UserAccount actor,
    required String jsonContent,
    required String safetySnapshotPassphrase,
  }) async {
    if (!actor.role.canBackupRestore) {
      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'LEGACY_RESTORE_DENIED',
        details: 'Karyawan mencoba impor backup JSON lama tanpa otorisasi.',
        success: false,
      );
      throw StateError('Akses ditolak: hanya Admin yang dapat mengimpor backup.');
    }

    // Validate JSON structure before creating snapshot or modifying DB
    _extractDataNode(jsonContent);

    final snapshotPath = await _createPreRestoreSnapshot(
      actor: actor,
      passphrase: safetySnapshotPassphrase,
    );

    final summary = await _applyValidatedJsonRestore(
      jsonContent,
      preRestoreSnapshotPath: snapshotPath,
    );

    await _authRepo.logAudit(
      actorName: actor.displayName,
      actorRole: actor.role.code,
      action: 'RESTORE_LEGACY_JSON',
      details:
          'Impor backup JSON lama berhasil (${summary.transactionsCount} tx).',
      success: true,
    );
    return summary;
  }

  Future<String> _createPreRestoreSnapshot({
    required UserAccount actor,
    required String passphrase,
  }) async {
    final currentJson = await buildDatabaseSnapshotJson();
    final encrypted = await BackupCryptoService.encryptBackup(
      plainJson: currentJson,
      passphrase: passphrase,
      appVersion: AppDeveloperConfig.appVersion,
      dbVersion: AppDatabase.dbVersion,
      createdBy: '${actor.username}-pre-restore',
    );
    final docsDir = await getApplicationDocumentsDirectory();
    final snapDir = Directory(p.join(docsDir.path, 'safety_snapshots'));
    if (!await snapDir.exists()) {
      await snapDir.create(recursive: true);
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final snapFile = File(p.join(snapDir.path, 'pre_restore_$ts.kbackup'));
    await snapFile.writeAsBytes(encrypted, flush: true);
    return snapFile.path;
  }

  Map<String, dynamic> _extractDataNode(String jsonContent) {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format file JSON tidak valid');
    }
    if (decoded['data'] is Map<String, dynamic>) {
      return decoded['data'] as Map<String, dynamic>;
    }
    if (decoded.containsKey('transactions') || decoded.containsKey('products')) {
      return decoded;
    }
    throw const FormatException('Struktur backup tidak dikenali');
  }

  Future<RestoreSummary> _applyValidatedJsonRestore(
    String jsonContent, {
    required String preRestoreSnapshotPath,
  }) async {
    final dataNode = _extractDataNode(jsonContent);
    final db = await AppDatabase.instance;

    return db.transaction((txn) async {
      const tablesToClear = [
        'consignment_settled_items',
        'consignment_settlements',
        'cash_entries',
        'operational_costs',
        'debt_payments',
        'debts',
        'transaction_items',
        'transactions',
        'customers',
        'categories',
        'products',
      ];
      for (final table in tablesToClear) {
        await txn.delete(table);
      }

      for (final raw in (dataNode['categories'] as List<dynamic>? ?? const [])) {
        final cat = Category.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'categories',
          cat.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      var productsCount = 0;
      for (final raw in (dataNode['products'] as List<dynamic>? ?? const [])) {
        final prod = Product.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'products',
          prod.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        productsCount++;
      }

      var customersCount = 0;
      for (final raw in (dataNode['customers'] as List<dynamic>? ?? const [])) {
        final cust = Customer.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'customers',
          cust.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        customersCount++;
      }

      var transactionsCount = 0;
      for (final raw
          in (dataNode['transactions'] as List<dynamic>? ?? const [])) {
        final tx =
            TransactionRecord.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'transactions',
          tx.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        for (final item in tx.items) {
          await txn.insert('transaction_items', {
            ...item.toMap(),
            'transactionId': tx.id,
          });
        }
        transactionsCount++;
      }

      var debtsCount = 0;
      for (final raw in (dataNode['debts'] as List<dynamic>? ?? const [])) {
        final debt = DebtRecord.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'debts',
          debt.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        debtsCount++;
      }

      final nowSync = DateTime.now().toIso8601String();
      final custRows = await txn.query('customers', columns: ['id']);
      for (final c in custRows) {
        final cid = c['id']?.toString();
        if (cid != null && cid.isNotEmpty) {
          await DebtRepository.recalculateCustomerDebtInTxn(
            txn,
            cid,
            nowSync,
          );
        }
      }

      for (final raw
          in (dataNode['debtPayments'] as List<dynamic>? ?? const [])) {
        final pay =
            DebtPaymentRecord.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'debt_payments',
          pay.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final raw
          in (dataNode['operationalCosts'] as List<dynamic>? ?? const [])) {
        final cost =
            OperationalCost.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'operational_costs',
          cost.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final rawCashEntries = dataNode['cashEntries'] as List<dynamic>?;
      if (rawCashEntries != null && rawCashEntries.isNotEmpty) {
        for (final raw in rawCashEntries) {
          final entry =
              CashEntry.fromMap(Map<String, dynamic>.from(raw as Map));
          await txn.insert(
            'cash_entries',
            entry.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      } else {
        // Backward compatibility: auto-promote legacy operationalCosts into cash_entries
        for (final raw
            in (dataNode['operationalCosts'] as List<dynamic>? ?? const [])) {
          final cost =
              OperationalCost.fromMap(Map<String, dynamic>.from(raw as Map));
          await txn.insert(
            'cash_entries',
            CashEntry.fromOperationalCost(cost).toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      for (final raw
          in (dataNode['consignmentSettlements'] as List<dynamic>? ??
              const [])) {
        await txn.insert(
          'consignment_settlements',
          Map<String, Object?>.from(raw as Map),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final raw
          in (dataNode['consignmentSettledItems'] as List<dynamic>? ??
              const [])) {
        await txn.insert(
          'consignment_settled_items',
          Map<String, Object?>.from(raw as Map),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final rawSettings = dataNode['settings'];
      if (rawSettings is List) {
        for (final entry in rawSettings) {
          final map = Map<String, dynamic>.from(entry as Map);
          final key = map['key']?.toString();
          if (key == null || key == AuthRepository.activeUserKey) continue;
          var val = map['value']?.toString() ?? '';
          if (val.startsWith('"') && val.endsWith('"') && val.length >= 2) {
            try {
              val = jsonDecode(val).toString();
            } catch (_) {}
          }
          await txn.insert(
            'settings',
            {'key': key, 'value': val},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      } else if (rawSettings is Map) {
        final converted = AppSettings.fromSettingsMap(
          rawSettings.map((k, v) => MapEntry(k.toString(), v.toString())),
        ).toSettingsMap();
        for (final entry in converted.entries) {
          await txn.insert(
            'settings',
            {'key': entry.key, 'value': entry.value},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      return RestoreSummary(
        productsCount: productsCount,
        customersCount: customersCount,
        transactionsCount: transactionsCount,
        debtsCount: debtsCount,
        preRestoreSnapshotPath: preRestoreSnapshotPath,
      );
    });
  }

  Future<void> clearAllBusinessData({required UserAccount actor}) async {
    if (!actor.role.canBackupRestore) {
      await _authRepo.logAudit(
        actorName: actor.displayName,
        actorRole: actor.role.code,
        action: 'RESET_DENIED',
        details: 'Karyawan mencoba menghapus seluruh data bisnis.',
        success: false,
      );
      throw StateError('Akses ditolak: hanya Admin yang dapat mereset data.');
    }

    final db = await AppDatabase.instance;
    await db.transaction((txn) async {
      const tables = [
        'consignment_settled_items',
        'consignment_settlements',
        'cash_entries',
        'operational_costs',
        'debt_payments',
        'debts',
        'transaction_items',
        'transactions',
        'customers',
        'categories',
        'products',
      ];
      for (final t in tables) {
        await txn.delete(t);
      }
    });

    await _authRepo.logAudit(
      actorName: actor.displayName,
      actorRole: actor.role.code,
      action: 'RESET_BUSINESS_DATA',
      details: 'Seluruh data bisnis direset oleh Admin.',
      success: true,
    );
  }

  Future<File> exportTransactionsCsv(
    List<TransactionRecord> transactions,
    String filePrefix,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln(
        'ID,Tanggal,Tipe,Metode,Subtotal,Pajak,Diskon,Total,Pelanggan,NoHP,Item');
    for (final tx in transactions) {
      final inv = AppFormatters.generateInvoiceNumber(tx.id);
      final itemsStr = tx.items
          .map((i) => '${i.productName} (${i.quantity}x${i.price})')
          .join('; ')
          .replaceAll('"', '""');
      final cust = (tx.customerName ?? '').replaceAll('"', '""');
      final phone = (tx.customerPhone ?? '').replaceAll('"', '""');
      buffer.writeln(
        '"$inv","${AppFormatters.dateTimeShortFromIso(tx.date)}","${tx.type.code}","${tx.paymentMethod.label}",${tx.subtotal},${tx.taxAmount},${tx.totalDiscount},${tx.total},"$cust","$phone","$itemsStr"',
      );
    }
    final dir = await getTemporaryDirectory();
    final stamp = AppFormatters.localDayKey(DateTime.now());
    final file = File(p.join(dir.path, '$filePrefix-$stamp.csv'));
    await file.writeAsString(buffer.toString());
    return file;
  }

  Future<File> exportDebtsCsv(List<DebtRecord> debts) async {
    final buffer = StringBuffer();
    buffer.writeln(
        'Pelanggan,Total Hutang,Sudah Bayar,Sisa,Status,Jatuh Tempo,Catatan');
    for (final d in debts) {
      final name = d.customerName.replaceAll('"', '""');
      final notes = (d.notes ?? '').replaceAll('"', '""');
      final due =
          d.dueDate != null ? AppFormatters.dateShortFromIso(d.dueDate!) : '';
      buffer.writeln(
        '"$name",${d.amount},${d.paidAmount},${d.remainingAmount},"${d.status.label}","$due","$notes"',
      );
    }
    final dir = await getTemporaryDirectory();
    final stamp = AppFormatters.localDayKey(DateTime.now());
    final file = File(p.join(dir.path, 'laporan-hutang-$stamp.csv'));
    await file.writeAsString(buffer.toString());
    return file;
  }

  Future<File> exportCashFlowCsv(
    List<CashEntry> entries,
    String filePrefix,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln(
        'Tanggal,Jenis,Kategori,Deskripsi,Nominal,Kanal,PengaruhiLaba,NoRef,Pencatat,Catatan');
    for (final e in entries) {
      final desc = e.description.replaceAll('"', '""');
      final cat = e.category.replaceAll('"', '""');
      final ref = (e.referenceNo ?? '').replaceAll('"', '""');
      final rec = e.recordedBy.replaceAll('"', '""');
      final notes = (e.notes ?? '').replaceAll('"', '""');
      buffer.writeln(
        '"${AppFormatters.dateTimeShortFromIso(e.date)}","${e.type.label}","$cat","$desc",${e.amount},"${e.paymentChannel.label}","${e.affectsProfit ? 'Ya' : 'Mutasi/Modal'}","$ref","$rec","$notes"',
      );
    }
    final dir = await getTemporaryDirectory();
    final stamp = AppFormatters.localDayKey(DateTime.now());
    final file = File(p.join(dir.path, '$filePrefix-$stamp.csv'));
    await file.writeAsString(buffer.toString());
    return file;
  }
}
