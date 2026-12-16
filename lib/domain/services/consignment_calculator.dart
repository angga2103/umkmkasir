import '../models/consignment.dart';
import '../models/product.dart';
import '../models/transaction.dart';

class ConsignmentCalculator {
  ConsignmentCalculator._();

  /// Builds supplier consignment reports from completed SALE transactions,
  /// subtracting any RETURN quantities and excluding already-settled (txId, productId) pairs.
  static List<SupplierReport> buildSupplierReports({
    required List<Product> consignmentProducts,
    required List<TransactionRecord> transactions,
    required Set<String> settledKeys, // "$txId::$productId"
    String? startLocalDate,
    String? endLocalDate,
  }) {
    final activeConsignments = consignmentProducts
        .where((p) =>
            p.isConsignment &&
            p.supplierName != null &&
            p.supplierName!.trim().isNotEmpty)
        .toList();

    if (activeConsignments.isEmpty) return const [];

    // Pre-compute returned qty per originalTransactionId + productId
    final returnedQtyByOrigTx = <String, int>{};
    for (final tx in transactions) {
      if (tx.status != 'completed' || !tx.isReturn) continue;
      final origId = tx.originalTransactionId;
      if (origId == null) continue;
      for (final item in tx.items) {
        final key = '$origId::${item.productId}';
        returnedQtyByOrigTx[key] = (returnedQtyByOrigTx[key] ?? 0) + item.quantity;
      }
    }

    final salesTxs = transactions.where((tx) {
      if (tx.isReturn || tx.status != 'completed') return false;
      if (startLocalDate != null && tx.localDate.compareTo(startLocalDate) < 0) {
        return false;
      }
      if (endLocalDate != null && tx.localDate.compareTo(endLocalDate) > 0) {
        return false;
      }
      return true;
    }).toList();

    final supplierProducts = <String, List<SupplierProductReport>>{};
    final supplierPhones = <String, String>{};

    for (final product in activeConsignments) {
      final supplierName = product.supplierName!.trim();
      supplierPhones[supplierName] ??= product.supplierPhone ?? '';

      var qtySold = 0;
      var revenue = 0;
      final txIds = <String>[];

      for (final tx in salesTxs) {
        final settledKey = '${tx.id}::${product.id}';
        if (settledKeys.contains(settledKey)) continue;

        for (final item in tx.items) {
          if (item.productId != product.id) continue;
          final returnedQty = returnedQtyByOrigTx[settledKey] ?? 0;
          final netQty = (item.quantity - returnedQty).clamp(0, item.quantity);
          if (netQty <= 0) continue;

          final netRevenue = item.quantity > 0
              ? ((item.subtotal * netQty) / item.quantity).round()
              : 0;
          qtySold += netQty;
          revenue += netRevenue;
          if (!txIds.contains(tx.id)) {
            txIds.add(tx.id);
          }
        }
      }

      if (qtySold <= 0) continue;

      final int storeShare;
      if (product.consignmentSystem == ConsignmentSystem.fixMargin) {
        storeShare = (product.marginNominal * qtySold).clamp(0, revenue);
      } else {
        storeShare = ((revenue * product.marginPercent) / 100)
            .round()
            .clamp(0, revenue);
      }
      final supplierShare = (revenue - storeShare).clamp(0, revenue);

      supplierProducts.putIfAbsent(supplierName, () => []).add(
            SupplierProductReport(
              productId: product.id,
              productName: product.name,
              qtySold: qtySold,
              revenue: revenue,
              supplierShare: supplierShare,
              storeShare: storeShare,
              transactionIds: txIds,
            ),
          );
    }

    return supplierProducts.entries.map((entry) {
      final list = entry.value;
      return SupplierReport(
        supplierName: entry.key,
        supplierPhone: supplierPhones[entry.key] ?? '',
        products: list,
        totalSold: list.fold(0, (s, p) => s + p.qtySold),
        totalRevenue: list.fold(0, (s, p) => s + p.revenue),
        totalSupplierShare: list.fold(0, (s, p) => s + p.supplierShare),
        totalStoreShare: list.fold(0, (s, p) => s + p.storeShare),
      );
    }).toList();
  }
}
