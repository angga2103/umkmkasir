import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/core/theme/app_theme.dart';
import 'package:umkm_kasir/domain/models/debt.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/ui/core/app_state.dart';
import 'package:umkm_kasir/ui/features/laporan/widgets/transaction_detail_sheet.dart';

void main() {
  testWidgets(
      'TransactionDetailSheet reflects partial installment (CICILAN) and full settlement (TELAH LUNAS)',
      (tester) async {
    final state = AppState();
    const debtTx = TransactionRecord(
      id: 'txdebt000001',
      date: '2026-12-18T10:00:00',
      localDate: '2026-12-18',
      items: [
        TransactionItem(
          productId: 'p1',
          productName: 'Beras 5kg',
          price: 75000,
          buyPrice: 65000,
          quantity: 1,
          subtotal: 75000,
        ),
      ],
      subtotal: 75000,
      total: 75000,
      paymentMethod: PaymentMethod.debt,
      customerId: 'cust1',
      customerName: 'Pak Budi',
      createdAt: '2026-12-18T10:00:00',
    );

    const partialDebt = DebtRecord(
      id: 'd1',
      customerId: 'cust1',
      customerName: 'Pak Budi',
      transactionId: 'txdebt000001',
      amount: 75000,
      paidAmount: 45000,
      remainingAmount: 30000,
      status: DebtStatus.active,
      createdAt: '2026-12-18T10:00:00',
      updatedAt: '2026-12-18T12:00:00',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: TransactionDetailSheet(
            transaction: debtTx,
            appState: state,
            linkedDebt: partialDebt,
          ),
        ),
      ),
    );

    expect(find.text('SEDANG DICICIL'), findsOneWidget);
    expect(find.text('Rp 45.000'), findsOneWidget);
    expect(find.text('Rp 30.000'), findsOneWidget);

    const paidDebt = DebtRecord(
      id: 'd1',
      customerId: 'cust1',
      customerName: 'Pak Budi',
      transactionId: 'txdebt000001',
      amount: 75000,
      paidAmount: 75000,
      remainingAmount: 0,
      status: DebtStatus.paid,
      createdAt: '2026-12-18T10:00:00',
      updatedAt: '2026-12-18T14:00:00',
    );

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('paid-sheet'),
        theme: AppTheme.light(),
        home: Scaffold(
          body: TransactionDetailSheet(
            transaction: debtTx,
            appState: state,
            linkedDebt: paidDebt,
          ),
        ),
      ),
    );

    expect(find.text('TELAH LUNAS'), findsOneWidget);
    expect(find.text('Rp 0 (Lunas)'), findsOneWidget);
  });
}
