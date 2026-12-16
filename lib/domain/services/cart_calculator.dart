import '../models/product.dart';
import '../models/transaction.dart';

class CartTotals {
  const CartTotals({
    required this.itemCount,
    required this.grossSubtotal,
    required this.totalDiscount,
    required this.subtotalAfterDiscount,
    required this.taxAmount,
    required this.total,
  });

  final int itemCount;
  final int grossSubtotal;
  final int totalDiscount;
  final int subtotalAfterDiscount;
  final int taxAmount;
  final int total;
}

class CartCalculator {
  CartCalculator._();

  static List<CartItem> addProduct(List<CartItem> cart, Product product) {
    final idx = cart.indexWhere((c) => c.productId == product.id);
    if (idx >= 0) {
      final existing = cart[idx];
      if (existing.quantity >= product.stock) {
        return cart;
      }
      final updated = [...cart];
      updated[idx] = existing.copyWith(quantity: existing.quantity + 1);
      return updated;
    }

    if (product.stock <= 0) return cart;

    return [
      ...cart,
      CartItem(
        productId: product.id,
        productName: product.name,
        sellPrice: product.sellPrice,
        wholesalePrice: product.wholesalePrice,
        buyPrice: product.buyPrice,
        maxStock: product.stock,
        quantity: 1,
      ),
    ];
  }

  static List<CartItem> updateQuantity(
    List<CartItem> cart,
    String productId,
    int quantity, {
    int? maxStockOverride,
  }) {
    if (quantity <= 0) {
      return cart.where((c) => c.productId != productId).toList();
    }
    return cart.map((c) {
      if (c.productId != productId) return c;
      final cap = maxStockOverride ?? c.maxStock;
      final clampedQty = cap > 0 ? quantity.clamp(1, cap) : quantity;
      return c.copyWith(quantity: clampedQty);
    }).toList();
  }

  static List<CartItem> toggleWholesale(
    List<CartItem> cart,
    String productId,
    bool useWholesale,
  ) {
    return cart.map((c) {
      if (c.productId != productId) return c;
      return c.copyWith(useWholesale: useWholesale && c.wholesalePrice > 0);
    }).toList();
  }

  static List<CartItem> setDiscount(
    List<CartItem> cart,
    String productId, {
    DiscountType? discountType,
    int? discountValue,
  }) {
    return cart.map((c) {
      if (c.productId != productId) return c;
      if (discountType == null || discountValue == null || discountValue <= 0) {
        return c.copyWith(clearDiscount: true);
      }
      final clampedVal = discountType == DiscountType.percent
          ? discountValue.clamp(0, 100)
          : discountValue.clamp(0, c.activeUnitPrice);
      if (clampedVal <= 0) {
        return c.copyWith(clearDiscount: true);
      }
      return c.copyWith(
        discountType: discountType,
        discountValue: clampedVal,
      );
    }).toList();
  }

  static CartTotals computeTotals(List<CartItem> cart, {int taxPercent = 0}) {
    var itemCount = 0;
    var gross = 0;
    var discount = 0;
    var netSubtotal = 0;

    for (final item in cart) {
      itemCount += item.quantity;
      gross += item.grossSubtotal;
      discount += item.discountAmount;
      netSubtotal += item.subtotal;
    }

    final safeTaxPct = taxPercent.clamp(0, 100);
    final taxAmount =
        safeTaxPct > 0 ? ((netSubtotal * safeTaxPct) / 100).round() : 0;

    return CartTotals(
      itemCount: itemCount,
      grossSubtotal: gross,
      totalDiscount: discount,
      subtotalAfterDiscount: netSubtotal,
      taxAmount: taxAmount,
      total: netSubtotal + taxAmount,
    );
  }
}
