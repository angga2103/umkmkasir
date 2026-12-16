import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/utils/formatters.dart';
import 'package:umkm_kasir/domain/models/debt.dart';
import 'package:umkm_kasir/domain/models/operational_cost.dart';
import 'package:umkm_kasir/domain/models/product.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/domain/services/cart_calculator.dart';
import 'package:umkm_kasir/domain/services/consignment_calculator.dart';
import 'package:umkm_kasir/domain/services/report_calculator.dart';
import 'package:umkm_kasir/domain/services/return_calculator.dart';

void main() {
  Product makeProduct({
    String id = 'p1',
    String name = 'Kopi Susu',
    int buyPrice = 10000,
    int sellPrice = 15000,
    int wholesalePrice = 13000,
    int stock = 5,
    bool isConsignment = false,
    String? supplierName,
    ConsignmentSystem consignmentSystem = ConsignmentSystem.bagiHasil,
    int marginPercent = 20,
    int marginNominal = 2000,
  }) {
    return Product(
      id: id,
      name: name,
      category: 'Minuman',
      buyPrice: buyPrice,
      sellPrice: sellPrice,
      wholesalePrice: wholesalePrice,
      stock: stock,
      minStock: 2,
      isConsignment: isConsignment,
      supplierName: supplierName,
      consignmentSystem: consignmentSystem,
      marginPercent: marginPercent,
      marginNominal: marginNominal,
      createdAt: '2026-12-16T00:00:00',
      updatedAt: '2026-12-16T00:00:00',
    );
  }

  group('CartCalculator', () {
    test('clamps quantity to product stock and removes at 0', () {
      final p = makeProduct(stock: 3);
      var cart = CartCalculator.addProduct(const [], p);
      cart = CartCalculator.updateQuantity(cart, 'p1', 10);
      expect(cart.single.quantity, 3);

      cart = CartCalculator.updateQuantity(cart, 'p1', 0);
      expect(cart, isEmpty);
    });

    test('clamps percent > 100 and nominal > unit price and applies wholesale + tax', () {
      final p = makeProduct(sellPrice: 10000, wholesalePrice: 8000, stock: 10);
      var cart = CartCalculator.addProduct(const [], p);
      cart = CartCalculator.updateQuantity(cart, 'p1', 2);
      cart = CartCalculator.toggleWholesale(cart, 'p1', true);
      expect(cart.single.activeUnitPrice, 8000);

      // Nominal discount larger than unit price clamps to unit price (subtotal = 0)
      cart = CartCalculator.setDiscount(
        cart,
        'p1',
        discountType: DiscountType.nominal,
        discountValue: 50000,
      );
      expect(cart.single.subtotal, 0);

      // 25% discount on 2 x 8000 = 16000 -> 4000 discount, 12000 net, +10% tax = 13200
      cart = CartCalculator.setDiscount(
        cart,
        'p1',
        discountType: DiscountType.percent,
        discountValue: 25,
      );
      final totals = CartCalculator.computeTotals(cart, taxPercent: 10);
      expect(totals.totalDiscount, 4000);
      expect(totals.subtotalAfterDiscount, 12000);
      expect(totals.taxAmount, 1200);
      expect(totals.total, 13200);
    });
  });

  group('ReturnCalculator', () {
    test('tracks prior returns and prevents returning more than remaining qty', () {
      const sale = TransactionRecord(
        id: 'tx1',
        date: '2026-12-16T09:00:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi',
            price: 10000,
            buyPrice: 6000,
            quantity: 5,
            subtotal: 40000, // 2000 discount per unit -> effective 8000
            discountType: DiscountType.nominal,
            discountValue: 2000,
          ),
        ],
        subtotal: 40000,
        total: 40000,
        totalDiscount: 10000,
        paymentMethod: PaymentMethod.debt,
        createdAt: '2026-12-16T09:00:00',
      );

      const priorReturn = TransactionRecord(
        id: 'ret1',
        date: '2026-12-16T10:00:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi',
            price: 8000,
            buyPrice: 6000,
            quantity: 2,
            subtotal: 16000,
          ),
        ],
        subtotal: -16000,
        total: -16000,
        paymentMethod: PaymentMethod.debt,
        type: TransactionType.returnTx,
        originalTransactionId: 'tx1',
        createdAt: '2026-12-16T10:00:00',
      );

      final info = ReturnCalculator.computeReturnableItems(sale, [priorReturn]).single;
      expect(info.remainingQty, 3);
      expect(info.unitRefundPrice, 8000);

      // Debt remaining is only 10000 after prior payments; returning 16000 clamps debt reduction to 10000
      const debt = DebtRecord(
        id: 'd1',
        customerId: 'c1',
        customerName: 'Budi',
        transactionId: 'tx1',
        amount: 40000,
        paidAmount: 30000,
        remainingAmount: 10000,
        status: DebtStatus.active,
        createdAt: '2026-12-16T09:00:00',
        updatedAt: '2026-12-16T09:00:00',
      );
      expect(ReturnCalculator.computeDebtAdjustment(debt, 16000), 10000);
    });
  });

  group('ReportCalculator', () {
    test('full return brings gross profit and net omset back to zero (no negative buyPrice bug)', () {
      final p = makeProduct(id: 'p1', buyPrice: 10000, sellPrice: 15000);
      const sale = TransactionRecord(
        id: 's1',
        date: '2026-12-16T08:00:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 15000,
            buyPrice: 10000,
            quantity: 1,
            subtotal: 15000,
          ),
        ],
        subtotal: 15000,
        total: 15000,
        paymentMethod: PaymentMethod.cash,
        createdAt: '2026-12-16T08:00:00',
      );
      const ret = TransactionRecord(
        id: 'r1',
        date: '2026-12-16T08:15:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 15000,
            buyPrice: 10000,
            quantity: 1,
            subtotal: 15000,
          ),
        ],
        subtotal: -15000,
        total: -15000,
        paymentMethod: PaymentMethod.cash,
        type: TransactionType.returnTx,
        originalTransactionId: 's1',
        createdAt: '2026-12-16T08:15:00',
      );

      final summary = ReportCalculator.summarize(
        transactions: [sale, ret],
        products: [p],
        costs: const [
          OperationalCost(
            id: 'op1',
            date: '2026-12-16T09:00:00',
            localDate: '2026-12-16',
            description: 'Listrik',
            amount: 2000,
            createdAt: '2026-12-16T09:00:00',
          ),
        ],
      );

      expect(summary.netOmset, 0);
      expect(summary.cogs, 0);
      expect(summary.grossProfit, 0);
      expect(summary.netProfit, -2000);
    });
  });

  group('ConsignmentCalculator', () {
    test('deducts returns and excludes already-settled transactions', () {
      final p = makeProduct(
        id: 'c1',
        name: 'Kue Basah',
        sellPrice: 5000,
        isConsignment: true,
        supplierName: 'Bu Ani',
        consignmentSystem: ConsignmentSystem.fixMargin,
        marginNominal: 1000,
      );

      const tx1 = TransactionRecord(
        id: 'tx1',
        date: '2026-12-16T08:00:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'c1',
            productName: 'Kue Basah',
            price: 5000,
            quantity: 4,
            subtotal: 20000,
          ),
        ],
        subtotal: 20000,
        total: 20000,
        paymentMethod: PaymentMethod.cash,
        createdAt: '2026-12-16T08:00:00',
      );

      const ret1 = TransactionRecord(
        id: 'ret1',
        date: '2026-12-16T09:00:00',
        localDate: '2026-12-16',
        items: [
          TransactionItem(
            productId: 'c1',
            productName: 'Kue Basah',
            price: 5000,
            quantity: 1,
            subtotal: 5000,
          ),
        ],
        subtotal: -5000,
        total: -5000,
        paymentMethod: PaymentMethod.cash,
        type: TransactionType.returnTx,
        originalTransactionId: 'tx1',
        createdAt: '2026-12-16T09:00:00',
      );

      final reports = ConsignmentCalculator.buildSupplierReports(
        consignmentProducts: [p],
        transactions: [tx1, ret1],
        settledKeys: const {},
      );
      expect(reports.length, 1);
      expect(reports.first.totalSold, 3);
      expect(reports.first.totalRevenue, 15000);
      expect(reports.first.totalStoreShare, 3000);
      expect(reports.first.totalSupplierShare, 12000);

      // Once settled, tx1::c1 is excluded
      final afterSettle = ConsignmentCalculator.buildSupplierReports(
        consignmentProducts: [p],
        transactions: [tx1, ret1],
        settledKeys: const {'tx1::c1'},
      );
      expect(afterSettle, isEmpty);
    });
  });

  group('AppFormatters', () {
    test('localDayKey preserves local calendar date without UTC backward shift', () {
      final localMidnight = DateTime(2026, 2, 28, 0, 15);
      expect(AppFormatters.localDayKey(localMidnight), '2026-02-28');
      expect(AppFormatters.formatWhatsAppNumber('0812-3456-7890'), '6281234567890');
    });
  });
}
