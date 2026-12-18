import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/domain/models/cash_entry.dart';
import 'package:umkm_kasir/domain/models/debt.dart';
import 'package:umkm_kasir/domain/models/operational_cost.dart';
import 'package:umkm_kasir/domain/models/product.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/domain/services/report_calculator.dart';
import 'package:umkm_kasir/domain/services/report_search.dart';

void main() {
  test('ReportCalculator synchronizes Cash In, Cash Out, Debt Payments, and Profit rules', () {
    const prod = Product(
      id: 'p1',
      name: 'Kopi Susu',
      category: 'Minuman',
      buyPrice: 6000,
      sellPrice: 12000,
      wholesalePrice: 10000,
      stock: 50,
      minStock: 5,
      createdAt: '2026-12-18T00:00:00',
      updatedAt: '2026-12-18T00:00:00',
    );

    final txs = [
      const TransactionRecord(
        id: 'tx_cash',
        date: '2026-12-18T08:00:00',
        localDate: '2026-12-18',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 12000,
            buyPrice: 6000,
            quantity: 2,
            subtotal: 24000,
          ),
        ],
        subtotal: 24000,
        total: 24000,
        paymentMethod: PaymentMethod.cash,
        cashReceived: 25000,
        changeAmount: 1000,
        createdAt: '2026-12-18T08:00:00',
      ),
      const TransactionRecord(
        id: 'tx_qris',
        date: '2026-12-18T09:00:00',
        localDate: '2026-12-18',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 12000,
            buyPrice: 6000,
            quantity: 1,
            subtotal: 12000,
          ),
        ],
        subtotal: 12000,
        total: 12000,
        paymentMethod: PaymentMethod.qris,
        createdAt: '2026-12-18T09:00:00',
      ),
      const TransactionRecord(
        id: 'tx_debt',
        date: '2026-12-18T10:00:00',
        localDate: '2026-12-18',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 12000,
            buyPrice: 6000,
            quantity: 1,
            subtotal: 12000,
          ),
        ],
        subtotal: 12000,
        total: 12000,
        paymentMethod: PaymentMethod.debt,
        customerId: 'c1',
        customerName: 'Budi',
        createdAt: '2026-12-18T10:00:00',
      ),
    ];

    final debtPayments = [
      const DebtPaymentRecord(
        id: 'dp1',
        debtId: 'd0',
        customerId: 'c1',
        amount: 15000,
        date: '2026-12-18T11:00:00',
        createdAt: '2026-12-18T11:00:00',
      ),
    ];

    final cashEntries = [
      // Modal awal laci: cash-in +100k, MUST NOT inflate Net Profit
      const CashEntry(
        id: 'c1',
        date: '2026-12-18T07:00:00',
        localDate: '2026-12-18',
        type: CashEntryType.income,
        category: 'Modal / Buka Kas',
        description: 'Modal awal laci pagi',
        amount: 100000,
        paymentChannel: CashPaymentChannel.cash,
        affectsProfit: false,
        recordedBy: 'Admin',
        createdAt: '2026-12-18T07:00:00',
        updatedAt: '2026-12-18T07:00:00',
      ),
      // Pendapatan jasa: transfer +10k, DOES increase Net Profit
      const CashEntry(
        id: 'c2',
        date: '2026-12-18T11:30:00',
        localDate: '2026-12-18',
        type: CashEntryType.income,
        category: 'Pendapatan Jasa / Ongkir',
        description: 'Ongkir antar kurir',
        amount: 10000,
        paymentChannel: CashPaymentChannel.transfer,
        affectsProfit: true,
        recordedBy: 'Kasir',
        createdAt: '2026-12-18T11:30:00',
        updatedAt: '2026-12-18T11:30:00',
      ),
      // Biaya listrik: cash-out -20k, DOES reduce Net Profit
      const CashEntry(
        id: 'c3',
        date: '2026-12-18T12:00:00',
        localDate: '2026-12-18',
        type: CashEntryType.expense,
        category: 'Operasional Toko',
        description: 'Token Listrik',
        amount: 20000,
        paymentChannel: CashPaymentChannel.cash,
        affectsProfit: true,
        recordedBy: 'Admin',
        createdAt: '2026-12-18T12:00:00',
        updatedAt: '2026-12-18T12:00:00',
      ),
      // Tarik prive: cash-out -50k, reduces drawer cash ONLY, not business profit
      const CashEntry(
        id: 'c4',
        date: '2026-12-18T13:00:00',
        localDate: '2026-12-18',
        type: CashEntryType.expense,
        category: 'Tarik Kas / Prive',
        description: 'Ambil uang setor bank',
        amount: 50000,
        paymentChannel: CashPaymentChannel.cash,
        affectsProfit: false,
        recordedBy: 'Admin',
        createdAt: '2026-12-18T13:00:00',
        updatedAt: '2026-12-18T13:00:00',
      ),
    ];

    final summary = ReportCalculator.summarize(
      transactions: txs,
      products: const [prod],
      // Pass duplicate id 'c3' as legacy OperationalCost to verify de-duplication
      costs: const [
        OperationalCost(
          id: 'c3',
          date: '2026-12-18T12:00:00',
          localDate: '2026-12-18',
          description: 'Token Listrik',
          amount: 20000,
          createdAt: '2026-12-18T12:00:00',
        ),
      ],
      cashEntries: cashEntries,
      debtPayments: debtPayments,
    );

    // Omset = 48.000 (4 cups), COGS = 24.000 -> GrossProfit = 24.000
    expect(summary.netOmset, 48000);
    expect(summary.cogs, 24000);
    expect(summary.grossProfit, 24000);
    expect(summary.otherOperatingIncome, 10000);
    expect(summary.operationalExpenses, 20000);
    // Net Profit = 24.000 + 10.000 - 20.000 = 14.000 (modal +100k & prive -50k excluded)
    expect(summary.netProfit, 14000);

    // Cash Flow includes ALL real money movements (debt sale 12k excluded until paid)
    expect(summary.cashSalesIn, 24000);
    expect(summary.qrisSalesIn, 12000);
    expect(summary.debtPaymentsIn, 15000);
    // Total Cash In = 24k (cash) + 12k (qris) + 15k (debt pay) + 100k (modal) + 10k (jasa) = 161.000
    expect(summary.totalCashIn, 161000);
    // Total Cash Out = 20k + 50k = 70.000 (no double-count of c3)
    expect(summary.totalCashOut, 70000);
    expect(summary.netCashFlow, 91000);
    // Physical Drawer = 24k + 15k + 100k - 20k - 50k = 69.000
    expect(summary.netCashDrawerFlow, 69000);
    // Non-cash = 12k (qris) + 10k (transfer) = 22.000
    expect(summary.netNonCashFlow, 22000);
  });

  test('CashEntry converts from legacy OperationalCost and filters via ReportSearch', () {
    const oldCost = OperationalCost(
      id: 'old1',
      date: '2026-12-10T09:00:00',
      localDate: '2026-12-10',
      description: 'Beli Plastik Kresek',
      amount: 15000,
      createdAt: '2026-12-10T09:00:00',
    );
    final migrated = CashEntry.fromOperationalCost(oldCost);
    expect(migrated.isExpense, isTrue);
    expect(migrated.affectsProfit, isTrue);
    expect(migrated.category, 'Biaya Operasional');

    final found = ReportSearch.filterCashEntries([migrated], 'plastik');
    expect(found.length, 1);
    expect(ReportSearch.filterCashEntries([migrated], 'bensin'), isEmpty);
  });
}
