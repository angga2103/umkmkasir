import '../models/debt.dart';
import '../models/transaction.dart';

class ReturnableItemInfo {
  const ReturnableItemInfo({
    required this.item,
    required this.alreadyReturnedQty,
  });

  final TransactionItem item;
  final int alreadyReturnedQty;

  int get remainingQty => (item.quantity - alreadyReturnedQty).clamp(0, item.quantity);
  int get unitRefundPrice => item.effectiveUnitPrice;
}

class ReturnCalculator {
  ReturnCalculator._();

  /// Computes remaining returnable quantities per productId so the same sale
  /// cannot be returned beyond the originally purchased quantity.
  static List<ReturnableItemInfo> computeReturnableItems(
    TransactionRecord originalSale,
    List<TransactionRecord> existingReturnsForSale,
  ) {
    final returnedQtyMap = <String, int>{};
    for (final retTx in existingReturnsForSale) {
      if (retTx.status != 'completed' || !retTx.isReturn) continue;
      for (final item in retTx.items) {
        returnedQtyMap[item.productId] =
            (returnedQtyMap[item.productId] ?? 0) + item.quantity;
      }
    }

    return originalSale.items.map((item) {
      final prev = returnedQtyMap[item.productId] ?? 0;
      return ReturnableItemInfo(
        item: item,
        alreadyReturnedQty: prev,
      );
    }).toList();
  }

  /// Calculates clamped debt reduction when returning a debt sale.
  static int computeDebtAdjustment(DebtRecord? relatedDebt, int returnTotal) {
    if (relatedDebt == null || returnTotal <= 0) return 0;
    return returnTotal.clamp(0, relatedDebt.remainingAmount);
  }
}
