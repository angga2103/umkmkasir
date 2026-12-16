enum PaymentMethod {
  cash('cash'),
  qris('qris'),
  debt('debt');

  const PaymentMethod(this.code);
  final String code;

  static PaymentMethod fromCode(String? code) {
    return PaymentMethod.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PaymentMethod.cash,
    );
  }

  String get label {
    switch (this) {
      case PaymentMethod.cash:
        return 'Tunai';
      case PaymentMethod.qris:
        return 'QRIS';
      case PaymentMethod.debt:
        return 'Hutang';
    }
  }
}

enum TransactionType {
  sale('SALE'),
  returnTx('RETURN');

  const TransactionType(this.code);
  final String code;

  static TransactionType fromCode(String? code) {
    return code == 'RETURN' ? TransactionType.returnTx : TransactionType.sale;
  }
}

enum DiscountType {
  nominal('NOMINAL'),
  percent('PERCENT');

  const DiscountType(this.code);
  final String code;

  static DiscountType? fromCode(String? code) {
    if (code == 'NOMINAL') return DiscountType.nominal;
    if (code == 'PERCENT') return DiscountType.percent;
    return null;
  }
}

class TransactionItem {
  const TransactionItem({
    required this.productId,
    required this.productName,
    required this.price,
    this.buyPrice = 0,
    required this.quantity,
    required this.subtotal,
    this.discountType,
    this.discountValue = 0,
    this.isWholesale = false,
    this.notes,
  });

  final String productId;
  final String productName;
  final int price;
  final int buyPrice;
  final int quantity;
  final int subtotal;
  final DiscountType? discountType;
  final int discountValue;
  final bool isWholesale;
  final String? notes;

  int get discountAmount {
    if (discountType == null || discountValue <= 0 || quantity <= 0) return 0;
    final gross = price * quantity;
    final raw = discountType == DiscountType.nominal
        ? discountValue * quantity
        : ((gross * discountValue) / 100).round();
    return raw.clamp(0, gross);
  }

  /// Effective paid unit price after item discount (used for accurate partial returns).
  int get effectiveUnitPrice {
    if (quantity <= 0) return price;
    return (subtotal / quantity).round();
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'price': price,
        'buyPrice': buyPrice,
        'quantity': quantity,
        'subtotal': subtotal,
        'discountType': discountType?.code,
        'discountValue': discountValue,
        'isWholesale': isWholesale ? 1 : 0,
        'notes': notes,
      };

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'productName': productName,
        'price': price,
        'buyPrice': buyPrice,
        'quantity': quantity,
        'subtotal': subtotal,
        'discountType': discountType?.code,
        'discountValue': discountValue,
        'isWholesale': isWholesale,
        'notes': notes,
      };

  factory TransactionItem.fromMap(Map<String, dynamic> map) {
    return TransactionItem(
      productId: map['productId']?.toString() ?? '',
      productName: map['productName']?.toString() ?? '',
      price: (map['price'] as num?)?.round() ?? 0,
      buyPrice: (map['buyPrice'] as num?)?.round() ?? 0,
      quantity: (map['quantity'] as num?)?.round() ?? 0,
      subtotal: (map['subtotal'] as num?)?.round() ?? 0,
      discountType: DiscountType.fromCode(map['discountType']?.toString()),
      discountValue: (map['discountValue'] as num?)?.round() ?? 0,
      isWholesale: map['isWholesale'] == 1 || map['isWholesale'] == true,
      notes: map['notes']?.toString(),
    );
  }
}

class CartItem {
  const CartItem({
    required this.productId,
    required this.productName,
    required this.sellPrice,
    required this.wholesalePrice,
    required this.buyPrice,
    required this.maxStock,
    required this.quantity,
    this.useWholesale = false,
    this.discountType,
    this.discountValue = 0,
    this.notes,
  });

  final String productId;
  final String productName;
  final int sellPrice;
  final int wholesalePrice;
  final int buyPrice;
  final int maxStock;
  final int quantity;
  final bool useWholesale;
  final DiscountType? discountType;
  final int discountValue;
  final String? notes;

  int get activeUnitPrice =>
      useWholesale && wholesalePrice > 0 ? wholesalePrice : sellPrice;

  int get grossSubtotal => activeUnitPrice * quantity;

  int get discountAmount {
    if (discountType == null || discountValue <= 0 || quantity <= 0) return 0;
    final raw = discountType == DiscountType.nominal
        ? discountValue * quantity
        : ((grossSubtotal * discountValue) / 100).round();
    return raw.clamp(0, grossSubtotal);
  }

  int get subtotal => grossSubtotal - discountAmount;

  CartItem copyWith({
    int? quantity,
    bool? useWholesale,
    DiscountType? discountType,
    bool clearDiscount = false,
    int? discountValue,
    String? notes,
  }) {
    return CartItem(
      productId: productId,
      productName: productName,
      sellPrice: sellPrice,
      wholesalePrice: wholesalePrice,
      buyPrice: buyPrice,
      maxStock: maxStock,
      quantity: quantity ?? this.quantity,
      useWholesale: useWholesale ?? this.useWholesale,
      discountType: clearDiscount ? null : (discountType ?? this.discountType),
      discountValue: clearDiscount ? 0 : (discountValue ?? this.discountValue),
      notes: notes ?? this.notes,
    );
  }

  TransactionItem toTransactionItem() => TransactionItem(
        productId: productId,
        productName: productName,
        price: activeUnitPrice,
        buyPrice: buyPrice,
        quantity: quantity,
        subtotal: subtotal,
        discountType: discountAmount > 0 ? discountType : null,
        discountValue: discountAmount > 0 ? discountValue : 0,
        isWholesale: useWholesale && wholesalePrice > 0,
        notes: notes,
      );
}

class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.date,
    required this.localDate,
    required this.items,
    required this.subtotal,
    this.taxAmount = 0,
    required this.total,
    this.totalDiscount = 0,
    required this.paymentMethod,
    this.cashReceived,
    this.changeAmount,
    this.customerId,
    this.customerName,
    this.customerPhone,
    this.type = TransactionType.sale,
    this.originalTransactionId,
    this.status = 'completed',
    this.notes,
    required this.createdAt,
  });

  final String id;
  final String date;
  final String localDate;
  final List<TransactionItem> items;
  final int subtotal;
  final int taxAmount;
  final int total;
  final int totalDiscount;
  final PaymentMethod paymentMethod;
  final int? cashReceived;
  final int? changeAmount;
  final String? customerId;
  final String? customerName;
  final String? customerPhone;
  final TransactionType type;
  final String? originalTransactionId;
  final String status;
  final String? notes;
  final String createdAt;

  bool get isReturn => type == TransactionType.returnTx;

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date,
        'localDate': localDate,
        'subtotal': subtotal,
        'taxAmount': taxAmount,
        'total': total,
        'totalDiscount': totalDiscount,
        'paymentMethod': paymentMethod.code,
        'cashReceived': cashReceived,
        'changeAmount': changeAmount,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'type': type.code,
        'originalTransactionId': originalTransactionId,
        'status': status,
        'notes': notes,
        'createdAt': createdAt,
      };

  Map<String, dynamic> toJson() => {
        ...toMap(),
        'change': changeAmount,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory TransactionRecord.fromMap(
    Map<String, dynamic> map, {
    List<TransactionItem>? items,
  }) {
    final rawDate = map['date']?.toString() ?? '';
    final parsed = DateTime.tryParse(rawDate)?.toLocal();
    final fallbackLocalDate = parsed != null
        ? '${parsed.year.toString().padLeft(4, '0')}-'
            '${parsed.month.toString().padLeft(2, '0')}-'
            '${parsed.day.toString().padLeft(2, '0')}'
        : (rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate);

    final rawItems = items ??
        ((map['items'] as List<dynamic>?)
                ?.map((e) => TransactionItem.fromMap(
                    Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const []);

    return TransactionRecord(
      id: map['id']?.toString() ?? '',
      date: rawDate,
      localDate: map['localDate']?.toString() ?? fallbackLocalDate,
      items: rawItems,
      subtotal: (map['subtotal'] as num?)?.round() ?? 0,
      taxAmount: (map['taxAmount'] as num?)?.round() ?? 0,
      total: (map['total'] as num?)?.round() ?? 0,
      totalDiscount: (map['totalDiscount'] as num?)?.round() ?? 0,
      paymentMethod: PaymentMethod.fromCode(map['paymentMethod']?.toString()),
      cashReceived: (map['cashReceived'] as num?)?.round(),
      changeAmount:
          (map['changeAmount'] as num? ?? map['change'] as num?)?.round(),
      customerId: map['customerId']?.toString(),
      customerName: map['customerName']?.toString(),
      customerPhone: map['customerPhone']?.toString(),
      type: TransactionType.fromCode(map['type']?.toString()),
      originalTransactionId: map['originalTransactionId']?.toString(),
      status: map['status']?.toString() ?? 'completed',
      notes: map['notes']?.toString(),
      createdAt: map['createdAt']?.toString() ?? rawDate,
    );
  }
}
