import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static const String dbName = 'kasir_umkm_mobile.db';
  static const int dbVersion = 3;

  static Database? _instance;

  static Future<Database> get instance async {
    if (_instance != null && _instance!.isOpen) {
      return _instance!;
    }
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, dbName);
    _instance = await openDatabase(
      dbPath,
      version: dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchemaV1(db);
        await _migrateToV2(db);
        await _migrateToV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _migrateToV2(db);
        }
        if (oldVersion < 3) {
          await _migrateToV3(db);
        }
      },
    );
    return _instance!;
  }

  /// Safe, non-destructive migration helper covering v1 -> v2 -> v3.
  static Future<void> migrateForTesting(
    Database db, {
    required int oldVersion,
  }) async {
    if (oldVersion < 2) {
      await _migrateToV2(db);
    }
    if (oldVersion < 3) {
      await _migrateToV3(db);
    }
  }

  static Future<void> createV1ForTesting(Database db) async {
    await _createSchemaV1(db);
  }

  static Future<void> _migrateToV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        displayName TEXT NOT NULL,
        role TEXT NOT NULL,
        passwordHash TEXT NOT NULL DEFAULT '',
        passwordSalt TEXT NOT NULL DEFAULT '',
        isActive INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_logs (
        id TEXT PRIMARY KEY,
        timestamp TEXT NOT NULL,
        actorName TEXT NOT NULL,
        actorRole TEXT NOT NULL,
        action TEXT NOT NULL,
        details TEXT NOT NULL,
        success INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_audit_ts ON audit_logs(timestamp)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_customerName ON transactions(customerName)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_items_productName ON transaction_items(productName)',
    );
  }

  /// Safe, non-destructive v3 migration adding structured `cash_entries`
  /// (Pemasukan & Pengeluaran Kas) and importing existing `operational_costs`.
  static Future<void> _migrateToV3(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        localDate TEXT NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        amount INTEGER NOT NULL DEFAULT 0,
        paymentChannel TEXT NOT NULL DEFAULT 'CASH',
        affectsProfit INTEGER NOT NULL DEFAULT 1,
        referenceNo TEXT,
        recordedBy TEXT NOT NULL DEFAULT '',
        notes TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cash_localDate ON cash_entries(localDate)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cash_type ON cash_entries(type)',
    );
    await db.execute('''
      INSERT OR IGNORE INTO cash_entries (
        id, date, localDate, type, category, description, amount,
        paymentChannel, affectsProfit, referenceNo, recordedBy, notes,
        createdAt, updatedAt
      )
      SELECT
        id, date, localDate, 'EXPENSE', 'Biaya Operasional', description,
        amount, 'CASH', 1, NULL, 'Migrasi', NULL, createdAt, createdAt
      FROM operational_costs
    ''');
  }

  static Future<void> _createSchemaV1(Database db) async {
    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        buyPrice INTEGER NOT NULL DEFAULT 0,
        sellPrice INTEGER NOT NULL DEFAULT 0,
        wholesalePrice INTEGER NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        minStock INTEGER NOT NULL DEFAULT 5,
        barcode TEXT,
        isConsignment INTEGER NOT NULL DEFAULT 0,
        supplierName TEXT,
        supplierPhone TEXT,
        consignmentSystem TEXT NOT NULL DEFAULT 'BAGI_HASIL',
        marginPercent INTEGER NOT NULL DEFAULT 0,
        marginNominal INTEGER NOT NULL DEFAULT 0,
        notes TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_products_cat ON products(category)');
    await db.execute('CREATE INDEX idx_products_barcode ON products(barcode)');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL UNIQUE,
        color TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        notes TEXT,
        totalDebt INTEGER NOT NULL DEFAULT 0,
        debtLimit INTEGER NOT NULL DEFAULT 500000,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        localDate TEXT NOT NULL,
        subtotal INTEGER NOT NULL DEFAULT 0,
        taxAmount INTEGER NOT NULL DEFAULT 0,
        total INTEGER NOT NULL DEFAULT 0,
        totalDiscount INTEGER NOT NULL DEFAULT 0,
        paymentMethod TEXT NOT NULL,
        cashReceived INTEGER,
        changeAmount INTEGER,
        customerId TEXT,
        customerName TEXT,
        customerPhone TEXT,
        type TEXT NOT NULL DEFAULT 'SALE',
        originalTransactionId TEXT,
        status TEXT NOT NULL DEFAULT 'completed',
        notes TEXT,
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_tx_localDate ON transactions(localDate)');
    await db.execute(
        'CREATE INDEX idx_tx_orig ON transactions(originalTransactionId)');
    await db.execute('CREATE INDEX idx_tx_cust ON transactions(customerId)');

    await db.execute('''
      CREATE TABLE transaction_items (
        itemRowId INTEGER PRIMARY KEY AUTOINCREMENT,
        transactionId TEXT NOT NULL,
        productId TEXT NOT NULL,
        productName TEXT NOT NULL,
        price INTEGER NOT NULL DEFAULT 0,
        buyPrice INTEGER NOT NULL DEFAULT 0,
        quantity INTEGER NOT NULL DEFAULT 0,
        subtotal INTEGER NOT NULL DEFAULT 0,
        discountType TEXT,
        discountValue INTEGER NOT NULL DEFAULT 0,
        isWholesale INTEGER NOT NULL DEFAULT 0,
        notes TEXT,
        FOREIGN KEY (transactionId) REFERENCES transactions(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_tx_items_txId ON transaction_items(transactionId)');

    await db.execute('''
      CREATE TABLE debts (
        id TEXT PRIMARY KEY,
        customerId TEXT NOT NULL,
        customerName TEXT NOT NULL,
        transactionId TEXT,
        amount INTEGER NOT NULL DEFAULT 0,
        paidAmount INTEGER NOT NULL DEFAULT 0,
        remainingAmount INTEGER NOT NULL DEFAULT 0,
        dueDate TEXT,
        status TEXT NOT NULL DEFAULT 'active',
        notes TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_debts_cust ON debts(customerId)');
    await db.execute('CREATE INDEX idx_debts_status ON debts(status)');

    await db.execute('''
      CREATE TABLE debt_payments (
        id TEXT PRIMARY KEY,
        debtId TEXT NOT NULL,
        customerId TEXT NOT NULL,
        amount INTEGER NOT NULL DEFAULT 0,
        date TEXT NOT NULL,
        notes TEXT,
        createdAt TEXT NOT NULL,
        FOREIGN KEY (debtId) REFERENCES debts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_debt_payments_debt ON debt_payments(debtId)');

    await db.execute('''
      CREATE TABLE operational_costs (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        localDate TEXT NOT NULL,
        description TEXT NOT NULL,
        amount INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_costs_localDate ON operational_costs(localDate)');

    await db.execute('''
      CREATE TABLE consignment_settlements (
        id TEXT PRIMARY KEY,
        supplierName TEXT NOT NULL,
        supplierPhone TEXT NOT NULL DEFAULT '',
        period TEXT NOT NULL,
        totalSold INTEGER NOT NULL DEFAULT 0,
        totalRevenue INTEGER NOT NULL DEFAULT 0,
        supplierShare INTEGER NOT NULL DEFAULT 0,
        storeShare INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'unpaid',
        paidAt TEXT,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE consignment_settled_items (
        txId TEXT NOT NULL,
        productId TEXT NOT NULL,
        settlementId TEXT NOT NULL,
        PRIMARY KEY (txId, productId)
      )
    ''');

    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }
}
