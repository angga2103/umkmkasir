import '../../core/utils/formatters.dart';
import '../models/cash_entry.dart';
import '../models/debt.dart';
import '../models/product.dart';
import '../models/transaction.dart';
import 'report_calculator.dart';

class ReportSearch {
  ReportSearch._();

  static List<TransactionRecord> filterTransactions(
    List<TransactionRecord> transactions,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return transactions;

    return transactions.where((tx) {
      final inv = AppFormatters.generateInvoiceNumber(tx.id).toLowerCase();
      if (inv.contains(q) || tx.id.toLowerCase().contains(q)) return true;

      final custName = (tx.customerName ?? '').toLowerCase();
      final custPhone = (tx.customerPhone ?? '').toLowerCase();
      if (custName.contains(q) || custPhone.contains(q)) return true;

      if (tx.paymentMethod.label.toLowerCase().contains(q)) return true;
      if ((tx.notes ?? '').toLowerCase().contains(q)) return true;
      if (tx.isReturn && 'retur'.contains(q)) return true;

      for (final item in tx.items) {
        if (item.productName.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  static List<DebtRecord> filterDebts(
    List<DebtRecord> debts,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return debts;

    return debts.where((d) {
      if (d.customerName.toLowerCase().contains(q)) return true;
      if (d.status.label.toLowerCase().contains(q)) return true;
      if ((d.notes ?? '').toLowerCase().contains(q)) return true;
      if (d.transactionId != null) {
        final inv =
            AppFormatters.generateInvoiceNumber(d.transactionId!).toLowerCase();
        if (inv.contains(q) || d.transactionId!.toLowerCase().contains(q)) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  static List<TopProductStat> filterTopProducts(
    List<TopProductStat> stats,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return stats;
    return stats
        .where((s) => s.name.toLowerCase().contains(q))
        .toList();
  }

  static List<Product> filterProducts(
    List<Product> products,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return products;
    return products
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            p.category.toLowerCase().contains(q) ||
            (p.barcode ?? '').toLowerCase().contains(q))
        .toList();
  }

  static List<CashEntry> filterCashEntries(
    List<CashEntry> entries,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return entries;
    return entries.where((e) {
      if (e.description.toLowerCase().contains(q)) return true;
      if (e.category.toLowerCase().contains(q)) return true;
      if (e.type.label.toLowerCase().contains(q)) return true;
      if (e.paymentChannel.label.toLowerCase().contains(q)) return true;
      if ((e.referenceNo ?? '').toLowerCase().contains(q)) return true;
      if ((e.notes ?? '').toLowerCase().contains(q)) return true;
      if (e.recordedBy.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }
}
