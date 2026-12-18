import 'dart:io';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;

import '../../core/utils/formatters.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/transaction.dart';
import 'receipt_formatter.dart';

class PremiumReceiptBuilder {
  PremiumReceiptBuilder._();

  /// Builds a compact, paper-saving ESC/POS sale receipt (58mm / 80mm).
  /// Transaction QR codes are intentionally omitted to save thermal paper
  /// since receipt QR scanning is not supported.
  static Future<List<int>> buildSaleReceipt({
    required TransactionRecord transaction,
    required AppSettings settings,
  }) async {
    if (transaction.items.isEmpty) {
      throw StateError('Data item transaksi kosong');
    }

    final profile = await CapabilityProfile.load();
    final paper = settings.paperSize == ReceiptPaperSize.mm80
        ? PaperSize.mm80
        : PaperSize.mm58;
    final generator = Generator(paper, profile);
    final w = settings.paperSize.charsPerLine;
    final bytes = <int>[];

    bytes.addAll(generator.reset());

    // Optional store logo (capped height to save paper)
    if (settings.logoPath.isNotEmpty) {
      final logoImg = await _loadProcessedLogo(
        settings.logoPath,
        maxWidth: settings.paperSize == ReceiptPaperSize.mm80 ? 220 : 160,
        maxHeight: 96,
      );
      if (logoImg != null) {
        bytes.addAll(generator.imageRaster(logoImg, align: PosAlign.center));
      }
    }

    // Compact Store Header (width size1 prevents awkward double-width wrapping on 58mm)
    final storeTitle = ReceiptFormatter.sanitize(
      settings.storeName.isEmpty ? 'WARUNG SAYA' : settings.storeName,
    );
    bytes.addAll(generator.text(
      storeTitle,
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size1,
      ),
    ));

    if (settings.storeSubtitle.trim().isNotEmpty) {
      for (final line in ReceiptFormatter.wrapText(settings.storeSubtitle, w)) {
        bytes.addAll(generator.text(
          line,
          styles: const PosStyles(align: PosAlign.center),
        ));
      }
    }

    if (settings.storeAddress.trim().isNotEmpty) {
      for (final line in ReceiptFormatter.wrapText(settings.storeAddress, w)) {
        bytes.addAll(generator.text(
          line,
          styles: const PosStyles(align: PosAlign.center),
        ));
      }
    }

    if (settings.storePhone.trim().isNotEmpty) {
      bytes.addAll(generator.text(
        ReceiptFormatter.sanitize('Telp: ${settings.storePhone}'),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));

    // Compact Transaction Metadata (1 line for Invoice + Date)
    final invNo = AppFormatters.generateInvoiceNumber(transaction.id);
    final dateCompact = ReceiptFormatter.formatDateCompact(transaction.date);
    bytes.addAll(
      generator.text(ReceiptFormatter.leftRight(invNo, dateCompact, w)),
    );

    final kasir = settings.ownerName.trim().isEmpty
        ? 'ADMIN'
        : settings.ownerName.trim();
    bytes.addAll(
      generator.text('Kasir: ${ReceiptFormatter.sanitize(kasir)}'),
    );

    if (transaction.customerName != null &&
        transaction.customerName!.trim().isNotEmpty) {
      bytes.addAll(
        generator.text(
          'Plg  : ${ReceiptFormatter.sanitize(transaction.customerName!)}',
        ),
      );
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));

    // Compact Items (no blank lines between items to save thermal paper)
    var totalQty = 0;
    for (final item in transaction.items) {
      totalQty += item.quantity;
      final tag = item.isWholesale ? ' [Grosir]' : '';
      for (final line in ReceiptFormatter.wrapText('${item.productName}$tag', w)) {
        bytes.addAll(generator.text(line, styles: const PosStyles(bold: true)));
      }

      final qtyPrice =
          ' ${item.quantity}x ${ReceiptFormatter.formatAmount(item.price)}';
      final subStr = ReceiptFormatter.formatAmount(item.subtotal);
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(qtyPrice, subStr, w)));

      if (item.discountAmount > 0) {
        final discLabel = item.discountType == DiscountType.percent
            ? ' Disc ${item.discountValue}%'
            : ' Disc';
        bytes.addAll(generator.text(
          ReceiptFormatter.leftRight(
            discLabel,
            '-${ReceiptFormatter.formatAmount(item.discountAmount)}',
            w,
          ),
        ));
      }
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));

    // Show subtotal/discount/tax only when adjustments exist
    if (transaction.totalDiscount > 0 || transaction.taxAmount > 0) {
      bytes.addAll(generator.text(
        ReceiptFormatter.leftRight(
          'Subtotal ($totalQty pcs)',
          ReceiptFormatter.formatAmount(
              transaction.subtotal + transaction.totalDiscount),
          w,
        ),
      ));
      if (transaction.totalDiscount > 0) {
        bytes.addAll(generator.text(
          ReceiptFormatter.leftRight(
            'Diskon',
            '-${ReceiptFormatter.formatAmount(transaction.totalDiscount)}',
            w,
          ),
        ));
      }
      if (transaction.taxAmount > 0) {
        bytes.addAll(generator.text(
          ReceiptFormatter.leftRight(
            'Pajak',
            ReceiptFormatter.formatAmount(transaction.taxAmount),
            w,
          ),
        ));
      }
    }

    // Prominent TOTAL without overflowing 58mm line width
    bytes.addAll(generator.text(
      ReceiptFormatter.leftRight(
        'TOTAL ($totalQty pcs)',
        ReceiptFormatter.formatAmount(transaction.total),
        w,
      ),
      styles: const PosStyles(
        bold: true,
        width: PosTextSize.size1,
        height: PosTextSize.size2,
      ),
    ));

    // Compact Payment & Status
    if (transaction.paymentMethod == PaymentMethod.cash) {
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Tunai',
        ReceiptFormatter.formatAmount(
            transaction.cashReceived ?? transaction.total),
        w,
      )));
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Kembalian',
        ReceiptFormatter.formatAmount(transaction.changeAmount ?? 0),
        w,
      )));
      bytes.addAll(generator.text(
        ReceiptFormatter.leftRight('Status', 'LUNAS', w),
        styles: const PosStyles(bold: true),
      ));
    } else if (transaction.paymentMethod == PaymentMethod.qris) {
      bytes.addAll(generator.text(
        ReceiptFormatter.leftRight('Bayar: QRIS', 'LUNAS', w),
        styles: const PosStyles(bold: true),
      ));
    } else {
      bytes.addAll(generator.text(
        ReceiptFormatter.leftRight('Bayar: HUTANG', 'BELUM LUNAS', w),
        styles: const PosStyles(bold: true),
      ));
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));

    // Compact Footer (no QR code)
    final footer = settings.footerNote.trim().isNotEmpty
        ? settings.footerNote
        : 'Terima kasih sudah berbelanja!';
    for (final line in ReceiptFormatter.wrapText(footer, w)) {
      bytes.addAll(generator.text(
        line,
        styles: const PosStyles(align: PosAlign.center),
      ));
    }
    if (settings.instagramHandle.trim().isNotEmpty) {
      final ig = settings.instagramHandle.trim().startsWith('@')
          ? settings.instagramHandle.trim()
          : '@${settings.instagramHandle.trim()}';
      bytes.addAll(generator.text(
        ReceiptFormatter.sanitize(ig),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    bytes.addAll(generator.feed(2));
    bytes.addAll(generator.cut(mode: PosCutMode.partial));
    return bytes;
  }

  static Future<List<int>> buildDebtReminderReceipt({
    required String customerName,
    required int amount,
    required AppSettings settings,
  }) async {
    final profile = await CapabilityProfile.load();
    final paper = settings.paperSize == ReceiptPaperSize.mm80
        ? PaperSize.mm80
        : PaperSize.mm58;
    final generator = Generator(paper, profile);
    final w = settings.paperSize.charsPerLine;
    final bytes = <int>[];

    bytes.addAll(generator.reset());
    bytes.addAll(generator.text(
      ReceiptFormatter.sanitize(
          settings.storeName.isEmpty ? 'WARUNG SAYA' : settings.storeName),
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size1,
      ),
    ));
    if (settings.storePhone.trim().isNotEmpty) {
      bytes.addAll(generator.text(
        ReceiptFormatter.sanitize('Telp: ${settings.storePhone}'),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));
    bytes.addAll(generator.text(
      'TAGIHAN HUTANG',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ));
    bytes.addAll(generator.text(
      ReceiptFormatter.leftRight('Plg', customerName, w),
    ));
    bytes.addAll(generator.text(ReceiptFormatter.leftRight(
      'Tgl',
      ReceiptFormatter.formatDateCompact(DateTime.now().toIso8601String()),
      w,
    )));
    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));
    bytes.addAll(generator.text(
      ReceiptFormatter.leftRight(
        'TAGIHAN',
        'Rp ${ReceiptFormatter.formatAmount(amount)}',
        w,
      ),
      styles: const PosStyles(
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size1,
      ),
    ));
    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));
    bytes.addAll(generator.text(
      'Mohon segera dilunasi. Terima kasih.',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.feed(2));
    bytes.addAll(generator.cut(mode: PosCutMode.partial));
    return bytes;
  }

  static Future<img.Image?> _loadProcessedLogo(
    String path, {
    required int maxWidth,
    int maxHeight = 96,
  }) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      var resized = decoded.width > maxWidth
          ? img.copyResize(decoded, width: maxWidth)
          : img.Image.from(decoded);
      if (resized.height > maxHeight) {
        resized = img.copyResize(resized, height: maxHeight);
      }

      // Ensure width is a multiple of 8 to avoid esc_pos_utils_plus _toRasterFormat bug
      final alignedWidth = ((resized.width + 7) ~/ 8) * 8;
      final canvas = img.Image(width: alignedWidth, height: resized.height);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      final offsetX = (alignedWidth - resized.width) ~/ 2;
      img.compositeImage(canvas, resized, dstX: offsetX, dstY: 0);
      return img.grayscale(canvas);
    } catch (_) {
      return null;
    }
  }
}
