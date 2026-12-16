import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/debt.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import '../../domain/services/cart_calculator.dart';
import '../../domain/services/return_calculator.dart';
import '../database/app_database.dart';

class ReturnRequestItem {
  const ReturnRequestItem({
    required this.productId,
    required this.productName,
    required this.quantity,
  });

  final String productId;
  final String productName;
  final int quantity;
}

class TransactionRepository {
  static const _uuid = Uuid();

  Future<List<TransactionRecord>> getTransactions({String? localDate}) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'transactions',
      where: localDate != null ? 'localDate = ?' : null,
      whereArgs: localDate != null ? [localDate] : null,
      orderBy: 'date DESC',
    );
    if (rows.isEmpty) return const [];
    return _attachItems(db, rows);
  }

  Future<List<TransactionRecord>> getTransactionsByLocalDatePrefix(
    String prefix,
  ) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'transactions',
      where: 'localDate LIKE ?',
      whereArgs: ['$prefix%'],
      orderBy: 'date DESC',
    );
    if (rows.isEmpty) return const [];
    return _attachItems(db, rows);
  }

  Future<List<TransactionRecord>> getTransactionsByLocalDateRange(
    String startLocalDate,
    String endLocalDate,
  ) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'transactions',
      where: 'localDate >= ? AND localDate <= ?',
      whereArgs: [startLocalDate, endLocalDate],
      orderBy: 'date DESC',
    );
    if (rows.isEmpty) return const [];
    return _attachItems(db, rows);
  }

  Future<TransactionRecord?> getTransaction(String id) async {
    final db = await AppDatabase.instance;
    final rows =
        await db.query('transactions', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final attached = await _attachItems(db, rows);
    return attached.first;
  }

  Future<List<TransactionRecord>> getReturnsForOriginal(
    String originalTxId,
  ) async {
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'transactions',
      where: "originalTransactionId = ? AND type = 'RETURN'",
      whereArgs: [originalTxId],
    );
    if (rows.isEmpty) return const [];
    return _attachItems(db, rows);
  }

  Future<List<TransactionRecord>> _attachItems(
    Database db,
    List<Map<String, Object?>> txRows,
  ) async {
    final ids = txRows.map((r) => r['id']!.toString()).toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    final itemRows = await db.query(
      'transaction_items',
      where: 'transactionId IN ($placeholders)',
      whereArgs: ids,
    );

    final itemsByTx = <String, List<TransactionItem>>{};
    for (final row in itemRows) {
      final txId = row['transactionId']!.toString();
      itemsByTx
          .putIfAbsent(txId, () => [])
          .add(TransactionItem.fromMap(Map<String, dynamic>.from(row)));
    }

    return txRows
        .map((row) => TransactionRecord.fromMap(
              Map<String, dynamic>.from(row),
              items: itemsByTx[row['id']!.toString()] ?? const [],
            ))
        .toList();
  }

  /// Atomic SQLite checkout: validates stock inside transaction, deducts stock,
  /// records snapshotted buyPrice on every TransactionItem, and creates Debt if needed.
  Future<TransactionRecord> checkout({
    required List<CartItem> cart,
    required PaymentMethod paymentMethod,
    int taxPercent = 0,
    int? cashReceived,
    Customer? customer,
    String? customerNameOverride,
    String? dueDate,
    String? notes,
    bool allowOverDebtLimit = false,
  }) async {
    if (cart.isEmpty) {
      throw StateError('Keranjang masih kosong');
    }

    final totals = CartCalculator.computeTotals(cart, taxPercent: taxPercent);

    if (paymentMethod == PaymentMethod.cash &&
        (cashReceived ?? 0) < totals.total) {
      throw StateError('Uang tunai yang diterima kurang');
    }
    if (paymentMethod == PaymentMethod.debt && customer == null) {
      throw StateError('Pilih pelanggan untuk transaksi hutang');
    }

    final db = await AppDatabase.instance;
    final nowDt = DateTime.now();
    final nowIso = nowDt.toIso8601String();
    final localDate = AppFormatters.localDayKey(nowDt);
    final txId = _uuid.v4().replaceAll('-', '').substring(0, 12);

    return db.transaction((txn) async {
      final txItems = <TransactionItem>[];

      for (final cartItem in cart) {
        final prodRows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [cartItem.productId],
        );
        if (prodRows.isEmpty) {
          throw StateError('Produk "${cartItem.productName}" tidak ditemukan');
        }
        final prod = Product.fromMap(Map<String, dynamic>.from(prodRows.first));
        if (prod.stock < cartItem.quantity) {
          throw StateError(
            'Stok "${prod.name}" tersisa ${prod.stock}, tidak cukup untuk ${cartItem.quantity}',
          );
        }

        await txn.update(
          'products',
          {'stock': prod.stock - cartItem.quantity, 'updatedAt': nowIso},
          where: 'id = ?',
          whereArgs: [prod.id],
        );

        txItems.add(
          cartItem
              .copyWith(quantity: cartItem.quantity)
              .toTransactionItem(),
        );
      }

      if (paymentMethod == PaymentMethod.debt && customer != null) {
        final custRows = await txn.query(
          'customers',
          where: 'id = ?',
          whereArgs: [customer.id],
        );
        if (custRows.isEmpty) {
          throw StateError('Pelanggan tidak ditemukan');
        }
        final freshCust =
            Customer.fromMap(Map<String, dynamic>.from(custRows.first));
        if (!allowOverDebtLimit && freshCust.willExceedLimit(totals.total)) {
          throw StateError(
            'Hutang melebihi limit ${AppFormatters.rupiah(freshCust.debtLimit)}',
          );
        }

        final debt = DebtRecord(
          id: _uuid.v4().replaceAll('-', '').substring(0, 12),
          customerId: freshCust.id,
          customerName: freshCust.name,
          transactionId: txId,
          amount: totals.total,
          paidAmount: 0,
          remainingAmount: totals.total,
          dueDate: dueDate,
          status: DebtStatus.active,
          notes: 'Hutang transaksi ${AppFormatters.generateInvoiceNumber(txId)}',
          createdAt: nowIso,
          updatedAt: nowIso,
        );
        await txn.insert('debts', debt.toMap());
        await txn.update(
          'customers',
          {
            'totalDebt': freshCust.totalDebt + totals.total,
            'updatedAt': nowIso,
          },
          where: 'id = ?',
          whereArgs: [freshCust.id],
        );
      }

      final changeAmount = paymentMethod == PaymentMethod.cash
          ? (cashReceived ?? 0) - totals.total
          : null;

      final resolvedCustomerName = customer?.name ??
          (customerNameOverride != null &&
                  customerNameOverride.trim().isNotEmpty
              ? customerNameOverride.trim()
              : null);

      final record = TransactionRecord(
        id: txId,
        date: nowIso,
        localDate: localDate,
        items: txItems,
        subtotal: totals.subtotalAfterDiscount,
        taxAmount: totals.taxAmount,
        total: totals.total,
        totalDiscount: totals.totalDiscount,
        paymentMethod: paymentMethod,
        cashReceived:
            paymentMethod == PaymentMethod.cash ? cashReceived : null,
        changeAmount: changeAmount,
        customerId: customer?.id,
        customerName: resolvedCustomerName,
        customerPhone: customer?.phone,
        type: TransactionType.sale,
        status: 'completed',
        notes: notes,
        createdAt: nowIso,
      );

      await txn.insert('transactions', record.toMap());
      for (final item in txItems) {
        await txn.insert('transaction_items', {
          ...item.toMap(),
          'transactionId': txId,
        });
      }

      return record;
    });
  }

  /// Atomic return processing: enforces remaining returnable quantity,
  /// uses effective discounted price, restores stock, and clamps debt adjustment.
  Future<TransactionRecord> processReturn({
    required String originalTxId,
    required List<ReturnRequestItem> itemsToReturn,
  }) async {
    if (itemsToReturn.isEmpty) {
      throw StateError('Pilih minimal 1 item untuk diretur');
    }

    final db = await AppDatabase.instance;
    final nowDt = DateTime.now();
    final nowIso = nowDt.toIso8601String();
    final localDate = AppFormatters.localDayKey(nowDt);
    final returnTxId = _uuid.v4().replaceAll('-', '').substring(0, 12);

    return db.transaction((txn) async {
      final origRows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [originalTxId],
      );
      if (origRows.isEmpty) {
        throw StateError('Transaksi asli tidak ditemukan');
      }
      final origAttached = await _attachItemsInTxn(txn, origRows);
      final original = origAttached.first;

      if (original.isReturn) {
        throw StateError('Tidak bisa retur dari transaksi retur');
      }

      final priorRetRows = await txn.query(
        'transactions',
        where: "originalTransactionId = ? AND type = 'RETURN'",
        whereArgs: [originalTxId],
      );
      final priorReturns = priorRetRows.isEmpty
          ? const <TransactionRecord>[]
          : await _attachItemsInTxn(txn, priorRetRows);

      final returnables =
          ReturnCalculator.computeReturnableItems(original, priorReturns);
      final returnableMap = {for (final r in returnables) r.item.productId: r};

      final returnItems = <TransactionItem>[];
      var returnSubtotal = 0;

      for (final req in itemsToReturn) {
        if (req.quantity <= 0) continue;
        final info = returnableMap[req.productId];
        if (info == null) {
          throw StateError('${req.productName} tidak ada pada transaksi asli');
        }
        if (req.quantity > info.remainingQty) {
          throw StateError(
            'Jumlah retur ${req.productName} melebihi sisa (${info.remainingQty})',
          );
        }

        final lineRefund = info.unitRefundPrice * req.quantity;
        returnSubtotal += lineRefund;

        returnItems.add(
          TransactionItem(
            productId: req.productId,
            productName: info.item.productName,
            price: info.unitRefundPrice,
            buyPrice: info.item.buyPrice,
            quantity: req.quantity,
            subtotal: lineRefund,
          ),
        );

        final prodRows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [req.productId],
        );
        if (prodRows.isNotEmpty) {
          final currentStock = (prodRows.first['stock'] as num?)?.round() ?? 0;
          await txn.update(
            'products',
            {'stock': currentStock + req.quantity, 'updatedAt': nowIso},
            where: 'id = ?',
            whereArgs: [req.productId],
          );
        }
      }

      if (returnItems.isEmpty) {
        throw StateError('Tidak ada item retur yang valid');
      }

      final returnTax = original.subtotal > 0 && original.taxAmount > 0
          ? ((returnSubtotal * original.taxAmount) / original.subtotal).round()
          : 0;
      final returnTotal = returnSubtotal + returnTax;

      if (original.paymentMethod == PaymentMethod.debt &&
          original.customerId != null) {
        final debtRows = await txn.query(
          'debts',
          where: "transactionId = ? AND status != 'paid'",
          whereArgs: [originalTxId],
          limit: 1,
        );
        if (debtRows.isNotEmpty) {
          final debt =
              DebtRecord.fromMap(Map<String, dynamic>.from(debtRows.first));
          final reduction =
              ReturnCalculator.computeDebtAdjustment(debt, returnTotal);
          if (reduction > 0) {
            final newAmount = (debt.amount - reduction).clamp(0, debt.amount);
            final newRemaining =
                (debt.remainingAmount - reduction).clamp(0, debt.remainingAmount);
            await txn.update(
              'debts',
              {
                'amount': newAmount,
                'remainingAmount': newRemaining,
                'status': newRemaining <= 0 ? 'paid' : debt.status.code,
                'updatedAt': nowIso,
              },
              where: 'id = ?',
              whereArgs: [debt.id],
            );

            final custRows = await txn.query(
              'customers',
              where: 'id = ?',
              whereArgs: [original.customerId],
            );
            if (custRows.isNotEmpty) {
              final curTotalDebt =
                  (custRows.first['totalDebt'] as num?)?.round() ?? 0;
              await txn.update(
                'customers',
                {
                  'totalDebt': (curTotalDebt - reduction).clamp(0, curTotalDebt),
                  'updatedAt': nowIso,
                },
                where: 'id = ?',
                whereArgs: [original.customerId],
              );
            }
          }
        }
      }

      final returnRecord = TransactionRecord(
        id: returnTxId,
        date: nowIso,
        localDate: localDate,
        items: returnItems,
        subtotal: -returnSubtotal,
        taxAmount: -returnTax,
        total: -returnTotal,
        paymentMethod: original.paymentMethod,
        customerId: original.customerId,
        customerName: original.customerName,
        customerPhone: original.customerPhone,
        type: TransactionType.returnTx,
        originalTransactionId: originalTxId,
        status: 'completed',
        notes: 'Retur dari ${AppFormatters.generateInvoiceNumber(originalTxId)}',
        createdAt: nowIso,
      );

      await txn.insert('transactions', returnRecord.toMap());
      for (final item in returnItems) {
        await txn.insert('transaction_items', {
          ...item.toMap(),
          'transactionId': returnTxId,
        });
      }

      return returnRecord;
    });
  }

  Future<List<TransactionRecord>> _attachItemsInTxn(
    Transaction txn,
    List<Map<String, Object?>> txRows,
  ) async {
    final ids = txRows.map((r) => r['id']!.toString()).toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    final itemRows = await txn.query(
      'transaction_items',
      where: 'transactionId IN ($placeholders)',
      whereArgs: ids,
    );
    final itemsByTx = <String, List<TransactionItem>>{};
    for (final row in itemRows) {
      final txId = row['transactionId']!.toString();
      itemsByTx
          .putIfAbsent(txId, () => [])
          .add(TransactionItem.fromMap(Map<String, dynamic>.from(row)));
    }
    return txRows
        .map((row) => TransactionRecord.fromMap(
              Map<String, dynamic>.from(row),
              items: itemsByTx[row['id']!.toString()] ?? const [],
            ))
        .toList();
  }
}
