enum ConsignmentSystem {
  bagiHasil('BAGI_HASIL'),
  fixMargin('FIX_MARGIN');

  const ConsignmentSystem(this.code);
  final String code;

  static ConsignmentSystem fromCode(String? code) {
    return code == 'FIX_MARGIN'
        ? ConsignmentSystem.fixMargin
        : ConsignmentSystem.bagiHasil;
  }

  String get label =>
      this == ConsignmentSystem.fixMargin ? 'Fix Margin' : 'Bagi Hasil';
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.buyPrice,
    required this.sellPrice,
    required this.wholesalePrice,
    required this.stock,
    required this.minStock,
    this.barcode,
    this.isConsignment = false,
    this.supplierName,
    this.supplierPhone,
    this.consignmentSystem = ConsignmentSystem.bagiHasil,
    this.marginPercent = 0,
    this.marginNominal = 0,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String category;
  final int buyPrice;
  final int sellPrice;
  final int wholesalePrice;
  final int stock;
  final int minStock;
  final String? barcode;
  final bool isConsignment;
  final String? supplierName;
  final String? supplierPhone;
  final ConsignmentSystem consignmentSystem;
  final int marginPercent;
  final int marginNominal;
  final String? notes;
  final String createdAt;
  final String updatedAt;

  bool get isOutOfStock => stock <= 0;
  bool get isLowStock => stock > 0 && stock <= minStock;

  Product copyWith({
    String? id,
    String? name,
    String? category,
    int? buyPrice,
    int? sellPrice,
    int? wholesalePrice,
    int? stock,
    int? minStock,
    String? barcode,
    bool? isConsignment,
    String? supplierName,
    String? supplierPhone,
    ConsignmentSystem? consignmentSystem,
    int? marginPercent,
    int? marginNominal,
    String? notes,
    String? createdAt,
    String? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      buyPrice: buyPrice ?? this.buyPrice,
      sellPrice: sellPrice ?? this.sellPrice,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      stock: stock ?? this.stock,
      minStock: minStock ?? this.minStock,
      barcode: barcode ?? this.barcode,
      isConsignment: isConsignment ?? this.isConsignment,
      supplierName: supplierName ?? this.supplierName,
      supplierPhone: supplierPhone ?? this.supplierPhone,
      consignmentSystem: consignmentSystem ?? this.consignmentSystem,
      marginPercent: marginPercent ?? this.marginPercent,
      marginNominal: marginNominal ?? this.marginNominal,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'buyPrice': buyPrice,
        'sellPrice': sellPrice,
        'wholesalePrice': wholesalePrice,
        'stock': stock,
        'minStock': minStock,
        'barcode': barcode,
        'isConsignment': isConsignment ? 1 : 0,
        'supplierName': supplierName,
        'supplierPhone': supplierPhone,
        'consignmentSystem': consignmentSystem.code,
        'marginPercent': marginPercent,
        'marginNominal': marginNominal,
        'notes': notes,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'buyPrice': buyPrice,
        'sellPrice': sellPrice,
        'wholesalePrice': wholesalePrice,
        'stock': stock,
        'minStock': minStock,
        'barcode': barcode,
        'isConsignment': isConsignment,
        'supplierName': supplierName,
        'supplierPhone': supplierPhone,
        'consignmentSystem': consignmentSystem.code,
        'marginPercent': marginPercent,
        'marginNominal': marginNominal,
        'notes': notes,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Product.fromMap(Map<String, dynamic> map) {
    final isCons = map['isConsignment'] == 1 || map['isConsignment'] == true;
    return Product(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      category: map['category']?.toString() ?? '',
      buyPrice: (map['buyPrice'] as num?)?.round() ?? 0,
      sellPrice: (map['sellPrice'] as num?)?.round() ?? 0,
      wholesalePrice: (map['wholesalePrice'] as num?)?.round() ?? 0,
      stock: (map['stock'] as num?)?.round() ?? 0,
      minStock: (map['minStock'] as num?)?.round() ?? 5,
      barcode: map['barcode']?.toString().trim().isEmpty == true
          ? null
          : map['barcode']?.toString(),
      isConsignment: isCons,
      supplierName: map['supplierName']?.toString().trim().isEmpty == true
          ? null
          : map['supplierName']?.toString(),
      supplierPhone: map['supplierPhone']?.toString().trim().isEmpty == true
          ? null
          : map['supplierPhone']?.toString(),
      consignmentSystem:
          ConsignmentSystem.fromCode(map['consignmentSystem']?.toString()),
      marginPercent: (map['marginPercent'] as num?)?.round() ?? 0,
      marginNominal: (map['marginNominal'] as num?)?.round() ?? 0,
      notes: map['notes']?.toString(),
      createdAt: map['createdAt']?.toString() ?? '',
      updatedAt: map['updatedAt']?.toString() ?? '',
    );
  }
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.color,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String color;
  final String createdAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'color': color,
        'createdAt': createdAt,
      };

  factory Category.fromMap(Map<String, dynamic> map) => Category(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        color: map['color']?.toString() ?? '#C2640A',
        createdAt: map['createdAt']?.toString() ?? '',
      );
}
