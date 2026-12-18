import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/domain/models/app_settings.dart';
import 'package:umkm_kasir/domain/models/transaction.dart';
import 'package:umkm_kasir/services/printer/premium_receipt_builder.dart';
import 'package:umkm_kasir/services/printer/receipt_formatter.dart';

bool _containsBytes(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || haystack.length < needle.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var matched = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matched = false;
        break;
      }
    }
    if (matched) return true;
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ReceiptFormatter sanitizes emojis, wraps text, and aligns columns', () {
    expect(ReceiptFormatter.sanitize('Terima kasih 🙏'), 'Terima kasih');
    final line = ReceiptFormatter.leftRight('TOTAL', '39.500', 16);
    expect(line.length, 16);
    expect(line.endsWith('39.500'), isTrue);
    final wrapped = ReceiptFormatter.wrapText('Kopi Susu Gula Aren Premium', 12);
    expect(wrapped.every((l) => l.length <= 12), isTrue);
    final compactDate = ReceiptFormatter.formatDateCompact('2026-12-18T13:14:00');
    expect(compactDate, '18/12/26 13:14');
  });

  test(
      'PremiumReceiptBuilder produces compact paper-saving ESC/POS bytes without transaction QR code',
      () async {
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
        TransactionItem(
          productId: '2',
          productName: 'Roti Bakar Keju',
          price: 12000,
          buyPrice: 7000,
          quantity: 1,
          subtotal: 12000,
        ),
      ],
      subtotal: 48000,
      total: 48000,
      paymentMethod: PaymentMethod.cash,
      cashReceived: 50000,
      changeAmount: 2000,
      customerName: 'Budi',
      createdAt: '2026-12-16T10:30:00',
    );

    final bytes58 = await PremiumReceiptBuilder.buildSaleReceipt(
      transaction: tx,
      settings: const AppSettings(
        storeName: 'WARUNG MAKMUR',
        storeAddress: 'Jl. Melati No. 10',
        storePhone: '08123456789',
        paperSize: ReceiptPaperSize.mm58,
        // Even if legacy setting had QR enabled, builder must never print QR
        qrPrintMode: QrPrintMode.nativeEscPos,
      ),
    );
    expect(bytes58.length, greaterThan(100));
    expect(_containsBytes(bytes58, const [0x1D, 0x28, 0x6B]), isFalse);
    final decoded58 = ascii.decode(
      bytes58.where((b) => b >= 0x0A && b <= 0x7E).toList(),
      allowInvalid: true,
    );
    expect(decoded58.contains('Scan Transaksi'), isFalse);
    expect(decoded58.contains('Plg  : Budi'), isTrue);
    expect(decoded58.contains('TOTAL (3 pcs)'), isTrue);

    final bytes80 = await PremiumReceiptBuilder.buildSaleReceipt(
      transaction: tx,
      settings: const AppSettings(
        storeName: 'WARUNG MAKMUR',
        paperSize: ReceiptPaperSize.mm80,
        qrPrintMode: QrPrintMode.rasterImage,
      ),
    );
    expect(bytes80.length, greaterThan(100));
    // No raster image QR when logoPath is empty (GS v 0 = 0x1D 0x76 0x30)
    expect(_containsBytes(bytes80, const [0x1D, 0x76, 0x30]), isFalse);
  });
}
