import '../../core/utils/formatters.dart';
import '../models/cash_entry.dart';
import '../models/debt.dart';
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
    required this.otherOperatingIncome,
    required this.operationalExpenses,
    required this.netProfit,
    required this.cashSalesIn,
    required this.qrisSalesIn,
    required this.debtPaymentsIn,
    required this.manualCashIn,
    required this.manualTransferIn,
    required this.cashReturnsOut,
    required this.manualCashOut,
    required this.manualTransferOut,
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

  /// Extra non-product business income (`CashEntry` income where `affectsProfit == true`)
  final int otherOperatingIncome;

  /// Operating expenses (`OperationalCost` + `CashEntry` expense where `affectsProfit == true`)
  final int operationalExpenses;

  /// Net profit = GrossProfit + OtherOperatingIncome - OperationalExpenses
  final int netProfit;

  // Cash flow breakdown
  final int cashSalesIn;
  final int qrisSalesIn;
  final int debtPaymentsIn;
  final int manualCashIn;
  final int manualTransferIn;
  final int cashReturnsOut;
  final int manualCashOut;
  final int manualTransferOut;

  int get totalManualIncome => manualCashIn + manualTransferIn;
  int get totalManualExpense => manualCashOut + manualTransferOut;

  int get totalCashIn =>
      cashSalesIn + qrisSalesIn + debtPaymentsIn + manualCashIn + manualTransferIn;

  int get totalCashOut => cashReturnsOut + manualCashOut + manualTransferOut;

  int get netCashFlow => totalCashIn - totalCashOut;

  /// Physical drawer cash delta (Tunai sales + debt payments + manual CASH in - Tunai returns - manual CASH out)
  int get netCashDrawerFlow =>
      cashSalesIn + debtPaymentsIn + manualCashIn - cashReturnsOut - manualCashOut;

  /// Digital/Bank channel delta (QRIS sales + manual TRANSFER in - manual TRANSFER out)
  int get netNonCashFlow => qrisSalesIn + manualTransferIn - manualTransferOut;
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

  /// Computes accurate profit & revenue AND synchronized cash flow accounting:
  /// - Net Omset = sum(SALE.total) - sum(abs(RETURN.total))
  /// - HPP (COGS) = sum(SALE item buyPrice * qty) - sum(RETURN item buyPrice * qty)
  /// - Gross Profit = (Net Omset - Net Tax) - HPP
  /// - Net Profit = Gross Profit + Profit-Affecting Cash Income - Operating Expenses
  /// - Net Cash Flow = (Cash/QRIS Sales + Debt Payments + All Cash Income) - (Cash/QRIS Returns + All Cash Expense)
  static PeriodFinancialSummary summarize({
    required List<TransactionRecord> transactions,
    required List<Product> products,
    List<OperationalCost> costs = const [],
    List<CashEntry> cashEntries = const [],
    List<DebtPaymentRecord> debtPayments = const [],
  }) {
    final productMap = {for (final p in products) p.id: p};

    var saleCount = 0;
    var returnCount = 0;
    var grossSales = 0;
    var totalReturns = 0;
    var totalDiscount = 0;
    var netTax = 0;
    var cogs = 0;

    var cashSalesIn = 0;
    var qrisSalesIn = 0;
    var cashReturnsOut = 0;

    for (final tx in transactions) {
      if (tx.status != 'completed') continue;

      if (!tx.isReturn) {
        saleCount++;
        grossSales += tx.total;
        totalDiscount += tx.totalDiscount;
        netTax += tx.taxAmount;
        if (tx.paymentMethod == PaymentMethod.cash) {
          cashSalesIn += tx.total;
        } else if (tx.paymentMethod == PaymentMethod.qris) {
          qrisSalesIn += tx.total;
        }
        for (final item in tx.items) {
          final buyPrice = item.buyPrice > 0
              ? item.buyPrice
              : (productMap[item.productId]?.buyPrice ?? 0);
          cogs += buyPrice * item.quantity;
        }
      } else {
        returnCount++;
        final absTotal = tx.total.abs();
        totalReturns += absTotal;
        netTax -= tx.taxAmount.abs();
        if (tx.paymentMethod != PaymentMethod.debt) {
          cashReturnsOut += absTotal;
        }
        for (final item in tx.items) {
          final buyPrice = item.buyPrice > 0
              ? item.buyPrice
              : (productMap[item.productId]?.buyPrice ?? 0);
          cogs -= buyPrice * item.quantity;
        }
      }
    }

    final debtPaymentsIn =
        debtPayments.fold<int>(0, (s, p) => s + p.amount);

    // Avoid double-counting if both cashEntries and legacy costs carry the same ID.
    final seenIds = <String>{};
    var otherOperatingIncome = 0;
    var operationalExpenses = 0;
    var manualCashIn = 0;
    var manualTransferIn = 0;
    var manualCashOut = 0;
    var manualTransferOut = 0;

    for (final entry in cashEntries) {
      if (entry.id.isNotEmpty) seenIds.add(entry.id);
      if (entry.isIncome) {
        if (entry.affectsProfit) {
          otherOperatingIncome += entry.amount;
        }
        if (entry.paymentChannel == CashPaymentChannel.cash) {
          manualCashIn += entry.amount;
        } else {
          manualTransferIn += entry.amount;
        }
      } else {
        if (entry.affectsProfit) {
          operationalExpenses += entry.amount;
        }
        if (entry.paymentChannel == CashPaymentChannel.cash) {
          manualCashOut += entry.amount;
        } else {
          manualTransferOut += entry.amount;
        }
      }
    }

    for (final cost in costs) {
      if (cost.id.isNotEmpty && seenIds.contains(cost.id)) continue;
      operationalExpenses += cost.amount;
      manualCashOut += cost.amount;
    }

    final netOmset = grossSales - totalReturns;
    final netPreTax = netOmset - netTax;
    final grossProfit = netPreTax - cogs;
    final netProfit = grossProfit + otherOperatingIncome - operationalExpenses;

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
      otherOperatingIncome: otherOperatingIncome,
      operationalExpenses: operationalExpenses,
      netProfit: netProfit,
      cashSalesIn: cashSalesIn,
      qrisSalesIn: qrisSalesIn,
      debtPaymentsIn: debtPaymentsIn,
      manualCashIn: manualCashIn,
      manualTransferIn: manualTransferIn,
      cashReturnsOut: cashReturnsOut,
      manualCashOut: manualCashOut,
      manualTransferOut: manualTransferOut,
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
