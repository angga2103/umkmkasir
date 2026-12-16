import '../../core/utils/formatters.dart';
import '../models/operational_cost.dart';
import '../models/product.dart';
import '../models/transaction.dart';

class PeriodFinancialSummary {
  const PeriodFinancialSummary({
    required this.saleCount,
    required this.returnCount,
    required this.grossSales,
    required this.totalReturns,
    required this.netOmset,
    required this.totalDiscount,
    required this.totalTax,
    required this.cogs,
    required this.grossProfit,
    required this.operationalExpenses,
    required this.netProfit,
  });

  final int saleCount;
  final int returnCount;
  final int grossSales;
  final int totalReturns;
  final int netOmset;
  final int totalDiscount;
  final int totalTax;
  final int cogs;
  final int grossProfit;
  final int operationalExpenses;
  final int netProfit;
}

class TopProductStat {
  const TopProductStat({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.revenue,
  });

  final String productId;
  final String name;
  final int quantity;
  final int revenue;
}

class PaymentMethodStat {
  const PaymentMethodStat({
    required this.method,
    required this.count,
    required this.netTotal,
  });

  final PaymentMethod method;
  final int count;
  final int netTotal;
}

class ReportCalculator {
  ReportCalculator._();

  /// Computes accurate profit & revenue accounting for returns properly:
  /// - Net Omset = sum(SALE.total) - sum(abs(RETURN.total))
  /// - HPP (COGS) = sum(SALE item buyPrice * qty) - sum(RETURN item buyPrice * qty)
  /// - Gross Profit = (Net Omset - Net Tax) - HPP
  /// - Net Profit = Gross Profit - Operational Expenses
  static PeriodFinancialSummary summarize({
    required List<TransactionRecord> transactions,
    required List<Product> products,
    required List<OperationalCost> costs,
  }) {
    final productMap = {for (final p in products) p.id: p};

    var saleCount = 0;
    var returnCount = 0;
    var grossSales = 0;
    var totalReturns = 0;
    var totalDiscount = 0;
    var netTax = 0;
    var cogs = 0;

    for (final tx in transactions) {
      if (tx.status != 'completed') continue;

      if (!tx.isReturn) {
        saleCount++;
        grossSales += tx.total;
        totalDiscount += tx.totalDiscount;
        netTax += tx.taxAmount;
        for (final item in tx.items) {
          final buyPrice = item.buyPrice > 0
              ? item.buyPrice
              : (productMap[item.productId]?.buyPrice ?? 0);
          cogs += buyPrice * item.quantity;
        }
      } else {
        returnCount++;
        totalReturns += tx.total.abs();
        netTax -= tx.taxAmount.abs();
        for (final item in tx.items) {
          final buyPrice = item.buyPrice > 0
              ? item.buyPrice
              : (productMap[item.productId]?.buyPrice ?? 0);
          cogs -= buyPrice * item.quantity;
        }
      }
    }

    final netOmset = grossSales - totalReturns;
    final netPreTax = netOmset - netTax;
    final grossProfit = netPreTax - cogs;
    final opCostTotal = costs.fold(0, (s, c) => s + c.amount);
    final netProfit = grossProfit - opCostTotal;

    return PeriodFinancialSummary(
      saleCount: saleCount,
      returnCount: returnCount,
      grossSales: grossSales,
      totalReturns: totalReturns,
      netOmset: netOmset,
      totalDiscount: totalDiscount,
      totalTax: netTax,
      cogs: cogs,
      grossProfit: grossProfit,
      operationalExpenses: opCostTotal,
      netProfit: netProfit,
    );
  }

  static List<TopProductStat> topProducts(
    List<TransactionRecord> transactions, {
    int limit = 5,
  }) {
    final map = <String, ({String name, int qty, int rev})>{};
    for (final tx in transactions) {
      if (tx.status != 'completed') continue;
      final sign = tx.isReturn ? -1 : 1;
      for (final item in tx.items) {
        final prev = map[item.productId];
        final nextQty = (prev?.qty ?? 0) + (sign * item.quantity);
        final nextRev = (prev?.rev ?? 0) + (sign * item.subtotal);
        map[item.productId] = (
          name: prev?.name ?? item.productName,
          qty: nextQty,
          rev: nextRev,
        );
      }
    }

    final list = map.entries
        .where((e) => e.value.qty > 0)
        .map((e) => TopProductStat(
              productId: e.key,
              name: e.value.name,
              quantity: e.value.qty,
              revenue: e.value.rev,
            ))
        .toList()
      ..sort((a, b) => b.quantity.compareTo(a.quantity));

    return list.take(limit).toList();
  }

  static List<PaymentMethodStat> paymentBreakdown(
    List<TransactionRecord> transactions,
  ) {
    return PaymentMethod.values.map((method) {
      final matching = transactions.where(
        (t) => t.status == 'completed' && t.paymentMethod == method,
      );
      var count = 0;
      var total = 0;
      for (final tx in matching) {
        if (!tx.isReturn) count++;
        total += tx.total;
      }
      return PaymentMethodStat(method: method, count: count, netTotal: total);
    }).toList();
  }

  static List<({String label, String dayKey, int total})> dailySeries(
    List<TransactionRecord> transactions,
    List<DateTime> days,
  ) {
    final totalsByDay = <String, int>{};
    for (final tx in transactions) {
      if (tx.status != 'completed') continue;
      totalsByDay[tx.localDate] = (totalsByDay[tx.localDate] ?? 0) + tx.total;
    }
    return days.map((d) {
      final key = AppFormatters.localDayKey(d);
      return (
        label: AppFormatters.weekdayShort(d),
        dayKey: key,
        total: totalsByDay[key] ?? 0,
      );
    }).toList();
  }
}
