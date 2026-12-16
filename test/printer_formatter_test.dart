import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/domain/models/app_settings.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/services/printer/premium_receipt_builder.dart';
import 'package:umkm_kasir/services/printer/receipt_formatter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ReceiptFormatter sanitizes emojis, wraps text, and aligns columns', () {
    expect(ReceiptFormatter.sanitize('Terima kasih 🙏'), 'Terima kasih');
    final line = ReceiptFormatter.leftRight('TOTAL', '39.500', 16);
    expect(line.length, 16);
    expect(line.endsWith('39.500'), isTrue);
    final wrapped = ReceiptFormatter.wrapText('Kopi Susu Gula Aren Premium', 12);
    expect(wrapped.every((l) => l.length <= 12), isTrue);
  });

  test('PremiumReceiptBuilder produces ESC/POS bytes for 58mm & 80mm with QR', () async {
    const tx = TransactionRecord(
      id: 'abcd1234efgh',
      date: '2026-12-16T10:30:00',
      localDate: '2026-12-16',
      items: [
        TransactionItem(
          productId: '1',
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
      createdAt: '2026-12-16T10:30:00',
    );

    final bytes58 = await PremiumReceiptBuilder.buildSaleReceipt(
      transaction: tx,
      settings: const AppSettings(
        storeName: 'WARUNG MAKMUR',
        storeAddress: 'Jl. Melati No. 10',
        storePhone: '08123456789',
        paperSize: ReceiptPaperSize.mm58,
        qrPrintMode: QrPrintMode.rasterImage,
      ),
    );
    expect(bytes58.length, greaterThan(100));

    final bytes80 = await PremiumReceiptBuilder.buildSaleReceipt(
      transaction: tx,
      settings: const AppSettings(
        storeName: 'WARUNG MAKMUR',
        paperSize: ReceiptPaperSize.mm80,
        qrPrintMode: QrPrintMode.nativeEscPos,
      ),
    );
    expect(bytes80.length, greaterThan(100));
  });
}
