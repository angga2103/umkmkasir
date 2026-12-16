import 'package:url_launcher/url_launcher.dart';

import '../core/utils/formatters.dart';
import '../domain/models/debt.dart';
import '../domain/models/transaction.dart';

class DebtWithTransaction {
  const DebtWithTransaction({
    required this.debt,
    this.transaction,
    required this.invoiceNumber,
  });

  final DebtRecord debt;
  final TransactionRecord? transaction;
  final String invoiceNumber;
}

class WhatsAppService {
  WhatsAppService._();

  static String buildReceiptMessage({
    required String customerName,
    required TransactionRecord transaction,
    required String storeName,
  }) {
    final inv = AppFormatters.generateInvoiceNumber(transaction.id);
    final lines = <String>[
      'Halo *$customerName*!',
      '',
      'Berikut struk belanja Anda di *$storeName* ($inv):',
      '',
      ...transaction.items.map(
        (i) =>
            '- ${i.productName} x${i.quantity}: ${AppFormatters.rupiah(i.subtotal)}',
      ),
      '',
    ];
    if (transaction.totalDiscount > 0) {
      lines.add(
          'Diskon: -${AppFormatters.rupiah(transaction.totalDiscount)}');
    }
    if (transaction.taxAmount > 0) {
      lines.add('Pajak: ${AppFormatters.rupiah(transaction.taxAmount)}');
    }
    lines.add('*Total: ${AppFormatters.rupiah(transaction.total)}*');
    lines.add(
      'Metode: ${transaction.paymentMethod.label} (${transaction.paymentMethod == PaymentMethod.debt ? 'HUTANG' : 'LUNAS'})',
    );
    lines.add('');
    lines.add('Terima kasih sudah berbelanja!');
    return lines.join('\n');
  }

  static String buildEnterpriseDebtMessage({
    required String customerName,
    required String storeName,
    required List<DebtWithTransaction> debtsWithTx,
    required int totalDebt,
  }) {
    final lines = <String>[
      'Halo Bapak/Ibu *$customerName*',
      '',
      'Berikut rincian hutang Anda di *$storeName*:',
      '',
    ];

    for (final dwt in debtsWithTx) {
      lines.add('================================');
      lines.add(dwt.invoiceNumber);
      lines.add(AppFormatters.dateShortFromIso(dwt.debt.createdAt));
      lines.add('');

      final items = dwt.transaction?.items ?? const <TransactionItem>[];
      for (final item in items) {
        lines.add(item.productName);
        lines.add(
          '${item.quantity} x ${AppFormatters.rupiah(item.price)} = ${AppFormatters.rupiah(item.subtotal)}',
        );
      }

      lines.add('--------------------------------');
      lines.add('Total: ${AppFormatters.rupiah(dwt.debt.amount)}');
      if (dwt.debt.paidAmount > 0) {
        lines.add(
            'Cicilan dibayar: ${AppFormatters.rupiah(dwt.debt.paidAmount)}');
        lines.add('Sisa: ${AppFormatters.rupiah(dwt.debt.remainingAmount)}');
      }
    }

    lines.addAll([
      '================================',
      '',
      '*TOTAL HUTANG SAAT INI:*',
      '*${AppFormatters.rupiah(totalDebt)}*',
      '',
      'Mohon kesediaannya untuk melakukan pembayaran.',
      'Apabila sudah membayar, abaikan pesan ini.',
      '',
      'Terima kasih atas kepercayaannya.',
    ]);

    return lines.join('\n');
  }

  static String buildSimpleDebtMessage({
    required String customerName,
    required String storeName,
    required int totalDebt,
  }) {
    return [
      'Halo Bapak/Ibu *$customerName*,',
      '',
      'Kami dari *$storeName* mengingatkan total hutang Anda saat ini adalah *${AppFormatters.rupiah(totalDebt)}*.',
      '',
      'Mohon kiranya dapat segera dilunasi. Terima kasih.',
    ].join('\n');
  }

  static Future<bool> openWhatsApp({
    required String phone,
    required String message,
  }) async {
    final formatted = AppFormatters.formatWhatsAppNumber(phone);
    if (formatted.isEmpty) return false;
    final uri = Uri.parse(
      'https://wa.me/$formatted?text=${Uri.encodeComponent(message)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
