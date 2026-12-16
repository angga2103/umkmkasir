import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/product.dart';
import '../database/app_database.dart';

class ProductRepository {
  static const _uuid = Uuid();

  Future<List<Product>> getProducts() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('products', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> getProduct(String id) async {
    final db = await AppDatabase.instance;
    final rows = await db.query('products', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<Product?> findByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;
    final db = await AppDatabase.instance;
    final rows = await db.query(
      'products',
      where: 'barcode = ?',
      whereArgs: [trimmed],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<Product> saveProduct(Product product) async {
    final db = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    final isNew = product.id.isEmpty;
    final toSave = product.copyWith(
      id: isNew ? _uuid.v4() : product.id,
      createdAt: isNew || product.createdAt.isEmpty ? now : product.createdAt,
      updatedAt: now,
    );
    await db.insert(
      'products',
      toSave.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return toSave;
  }

  Future<void> deleteProduct(String id) async {
    final db = await AppDatabase.instance;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Category>> getCategories() async {
    final db = await AppDatabase.instance;
    final rows =
        await db.query('categories', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Category.fromMap).toList();
  }

  Future<Category> saveCategory(String name, {String color = '#C2640A'}) async {
    final db = await AppDatabase.instance;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Nama kategori tidak boleh kosong');
    }
    final existing = await db.query(
      'categories',
      where: 'LOWER(name) = LOWER(?)',
      whereArgs: [cleanName],
    );
    if (existing.isNotEmpty) {
      throw StateError('Kategori "$cleanName" sudah ada');
    }
    final category = Category(
      id: _uuid.v4(),
      name: cleanName,
      color: color,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.insert('categories', category.toMap());
    return category;
  }

  Future<void> deleteCategory(String id) async {
    final db = await AppDatabase.instance;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> seedDefaultDataIfEmpty() async {
    final db = await AppDatabase.instance;
    final existing = await db.query('products', limit: 1);
    if (existing.isNotEmpty) return;

    final now = DateTime.now().toIso8601String();
    final defaultCategories = [
      ('Minuman', '#3B82F6'),
      ('Makanan', '#10B981'),
      ('Rokok', '#F59E0B'),
      ('Sembako', '#8B5CF6'),
      ('Snack', '#EC4899'),
      ('Kebersihan', '#06B6D4'),
    ];

    await db.transaction((txn) async {
      for (final (name, color) in defaultCategories) {
        await txn.insert(
          'categories',
          Category(
            id: _uuid.v4(),
            name: name,
            color: color,
            createdAt: now,
          ).toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      final defaults = [
        ('Kopi Hitam', 'Minuman', 1500, 3000, 2500, 100, 20, null),
        ('Es Teh Manis', 'Minuman', 1000, 2000, 1800, 80, 20, null),
        ('Air Mineral 600ml', 'Minuman', 2500, 4000, 3500, 60, 12, null),
        ('Nasi Putih', 'Makanan', 2000, 3000, 2500, 50, 10, null),
        ('Ayam Goreng', 'Makanan', 8000, 15000, 13000, 20, 5, null),
        ('Tempe Goreng', 'Makanan', 1500, 3000, 2500, 30, 10, null),
        ('Gudang Garam Merah', 'Rokok', 22000, 25000, 23000, 40, 10, '8999999900001'),
        ('Sampoerna Mild', 'Rokok', 24000, 27000, 25000, 35, 10, null),
        ('Beras 5kg', 'Sembako', 55000, 65000, 60000, 15, 5, null),
        ('Minyak Goreng 1L', 'Sembako', 14000, 17000, 15500, 20, 5, null),
        ('Gula Pasir 1kg', 'Sembako', 13000, 15000, 14000, 18, 5, null),
        ('Chitato Original', 'Snack', 7000, 10000, 9000, 24, 6, null),
        ('Sabun Mandi Lifebuoy', 'Kebersihan', 4500, 6000, 5500, 15, 5, null),
        ('Shampo Sunsilk 70ml', 'Kebersihan', 5000, 7000, 6500, 12, 4, null),
      ];

      for (final item in defaults) {
        final product = Product(
          id: _uuid.v4(),
          name: item.$1,
          category: item.$2,
          buyPrice: item.$3,
          sellPrice: item.$4,
          wholesalePrice: item.$5,
          stock: item.$6,
          minStock: item.$7,
          barcode: item.$8,
          createdAt: now,
          updatedAt: now,
        );
        await txn.insert('products', product.toMap());
      }
    });
  }
}
