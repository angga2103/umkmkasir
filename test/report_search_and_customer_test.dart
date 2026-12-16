import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/utils/formatters.dart';
import 'package:umkm_kasir/domain/models/debt.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/domain/services/report_calculator.dart';
import 'package:umkm_kasir/domain/services/report_search.dart';

void main() {
  final txWithCustomer = TransactionRecord(
    id: 'abcd1234efgh',
    date: '2026-12-16T09:00:00',
    localDate: '2026-12-16',
    items: const [
      TransactionItem(
        productId: 'p1',
        productName: 'Kopi Susu Gula Aren',
        price: 18000,
        buyPrice: 9000,
        quantity: 2,
        subtotal: 36000,
      ),
    ],
    subtotal: 36000,
    total: 36000,
    paymentMethod: PaymentMethod.cash,
    cashReceived: 50000,
    changeAmount: 14000,
    customerName: 'Pak Budi Santoso',
    customerPhone: '081234567890',
    createdAt: '2026-12-16T09:00:00',
  );

  const txWalkIn = TransactionRecord(
    id: 'zzzz9999aaaa',
    date: '2026-12-16T10:00:00',
    localDate: '2026-12-16',
    items: [
      TransactionItem(
        productId: 'p2',
        productName: 'Beras 5kg',
        price: 65000,
        buyPrice: 55000,
        quantity: 1,
        subtotal: 65000,
      ),
    ],
    subtotal: 65000,
    total: 65000,
    paymentMethod: PaymentMethod.qris,
    createdAt: '2026-12-16T10:00:00',
  );

  test('ReportSearch matches invoice, customer name, and product name', () {
    final all = [txWithCustomer, txWalkIn];
    final inv = AppFormatters.generateInvoiceNumber(txWithCustomer.id);

    expect(ReportSearch.filterTransactions(all, inv), [txWithCustomer]);
    expect(ReportSearch.filterTransactions(all, 'budi'), [txWithCustomer]);
    expect(ReportSearch.filterTransactions(all, 'beras'), [txWalkIn]);
    expect(ReportSearch.filterTransactions(all, 'qris'), [txWalkIn]);
    expect(ReportSearch.filterTransactions(all, ''), all);
  });

  test('ReportSearch filters debt records by customer and invoice', () {
    const d1 = DebtRecord(
      id: 'd1',
      customerId: 'c1',
      customerName: 'Bu Sari Dewi',
      transactionId: 'abcd1234efgh',
      amount: 100000,
      paidAmount: 20000,
      remainingAmount: 80000,
      status: DebtStatus.overdue,
      createdAt: '2026-12-16T09:00:00',
      updatedAt: '2026-12-16T09:00:00',
    );
    expect(ReportSearch.filterDebts([d1], 'sari').length, 1);
    expect(ReportSearch.filterDebts([d1], 'jatuh tempo').length, 1);
    expect(
      ReportSearch.filterDebts(
        [d1],
        AppFormatters.generateInvoiceNumber('abcd1234efgh'),
      ).length,
      1,
    );
    expect(ReportSearch.filterDebts([d1], 'tidakada'), isEmpty);
  });

  test('Legacy TransactionRecord.fromMap without localDate remains backward compatible', () {
    final legacy = TransactionRecord.fromMap({
      'id': 'legacy01',
      'date': '2026-02-28T08:00:00.000Z',
      'subtotal': 10000,
      'total': 10000,
      'paymentMethod': 'cash',
      'items': [
        {
          'productId': 'p1',
          'productName': 'Kopi Hitam',
          'price': 5000,
          'quantity': 2,
          'subtotal': 10000,
        }
      ],
    });
    expect(legacy.localDate, isNotEmpty);
    expect(legacy.customerName, isNull);
    expect(legacy.items.single.quantity, 2);

    final top = ReportCalculator.topProducts([txWithCustomer, txWalkIn]);
    expect(ReportSearch.filterTopProducts(top, 'kopi').length, 1);
  });
}
