import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/debt.dart';
import '../../domain/models/operational_cost.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import '../database/app_database.dart';

class BackupRepository {
  /// Exports ALL database tables into a complete JSON backup file in app cache/docs.
  Future<File> exportFullJsonBackup() async {
    final db = await AppDatabase.instance;
    final products = await db.query('products');
    final categories = await db.query('categories');
    final customers = await db.query('customers');
    final transactions = await db.query('transactions');
    final transactionItems = await db.query('transaction_items');
    final debts = await db.query('debts');
    final debtPayments = await db.query('debt_payments');
    final operationalCosts = await db.query('operational_costs');
    final consignmentSettlements = await db.query('consignment_settlements');
    final consignmentSettledItems = await db.query('consignment_settled_items');
    final settings = await db.query('settings');

    // Also nest items per transaction for compatibility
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
      'version': '3.0-apk',
      'appName': 'Kasir UMKM Cepat',
      'timestamp': DateTime.now().toIso8601String(),
      'data': {
        'products': products,
        'categories': categories,
        'customers': customers,
        'transactions': enrichedTransactions,
        'debts': debts,
        'debtPayments': debtPayments,
        'operationalCosts': operationalCosts,
        'consignmentSettlements': consignmentSettlements,
        'consignmentSettledItems': consignmentSettledItems,
        'settings': settings,
      },
    };

    final dir = await getTemporaryDirectory();
    final stamp = AppFormatters.localDayKey(DateTime.now());
    final file = File(p.join(dir.path, 'kasir-umkm-backup-$stamp.json'));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    return file;
  }

  /// Restores either the APK v3 backup format OR the legacy Termux PWA v1/v2 JSON format.
  Future<void> restoreFromJsonString(String jsonContent) async {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('Format file JSON tidak valid');
    }

    final Map<String, dynamic> dataNode;
    if (decoded['data'] is Map<String, dynamic>) {
      dataNode = decoded['data'] as Map<String, dynamic>;
    } else if (decoded.containsKey('transactions') ||
        decoded.containsKey('products')) {
      dataNode = decoded;
    } else {
      throw FormatException('Struktur backup tidak dikenali');
    }

    final db = await AppDatabase.instance;

    await db.transaction((txn) async {
      const tablesToClear = [
        'consignment_settled_items',
        'consignment_settlements',
        'operational_costs',
        'debt_payments',
        'debts',
        'transaction_items',
        'transactions',
        'customers',
        'categories',
        'products',
        'settings',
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

      for (final raw in (dataNode['products'] as List<dynamic>? ?? const [])) {
        final prod = Product.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'products',
          prod.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final raw in (dataNode['customers'] as List<dynamic>? ?? const [])) {
        final cust = Customer.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'customers',
          cust.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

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
      }

      for (final raw in (dataNode['debts'] as List<dynamic>? ?? const [])) {
        final debt = DebtRecord.fromMap(Map<String, dynamic>.from(raw as Map));
        await txn.insert(
          'debts',
          debt.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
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
          if (key == null) continue;
          var val = map['value']?.toString() ?? '';
          // Strip JSON string quotes from legacy IndexedDB JSON.stringify values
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
    });
  }

  Future<void> clearAllBusinessData() async {
    final db = await AppDatabase.instance;
    await db.transaction((txn) async {
      const tables = [
        'consignment_settled_items',
        'consignment_settlements',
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
  }

  Future<File> exportTransactionsCsv(
    List<TransactionRecord> transactions,
    String filePrefix,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('ID,Tanggal,Tipe,Metode,Subtotal,Pajak,Diskon,Total,Pelanggan,Item');
    for (final tx in transactions) {
      final inv = AppFormatters.generateInvoiceNumber(tx.id);
      final itemsStr = tx.items
          .map((i) => '${i.productName} (${i.quantity}x${i.price})')
          .join('; ')
          .replaceAll('"', '""');
      final cust = (tx.customerName ?? '').replaceAll('"', '""');
      buffer.writeln(
        '"$inv","${AppFormatters.dateTimeShortFromIso(tx.date)}","${tx.type.code}","${tx.paymentMethod.label}",${tx.subtotal},${tx.taxAmount},${tx.totalDiscount},${tx.total},"$cust","$itemsStr"',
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
    buffer.writeln('Pelanggan,Total Hutang,Sudah Bayar,Sisa,Status,Jatuh Tempo,Catatan');
    for (final d in debts) {
      final name = d.customerName.replaceAll('"', '""');
      final notes = (d.notes ?? '').replaceAll('"', '""');
      final due = d.dueDate != null ? AppFormatters.dateShortFromIso(d.dueDate!) : '';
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
}
