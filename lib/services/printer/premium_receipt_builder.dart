import 'dart:io';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/transaction.dart';
import 'receipt_formatter.dart';

class PremiumReceiptBuilder {
  PremiumReceiptBuilder._();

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

    // Optional store logo
    if (settings.logoPath.isNotEmpty) {
      final logoImg = await _loadProcessedLogo(
        settings.logoPath,
        maxWidth: settings.paperSize == ReceiptPaperSize.mm80 ? 280 : 200,
      );
      if (logoImg != null) {
        bytes.addAll(generator.imageRaster(logoImg, align: PosAlign.center));
        bytes.addAll(generator.feed(1));
      }
    }

    // Store Header
    bytes.addAll(generator.text(
      ReceiptFormatter.sanitize(
          settings.storeName.isEmpty ? 'WARUNG SAYA' : settings.storeName),
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
      ),
    ));

    final subtitle = settings.storeSubtitle.trim().isNotEmpty
        ? settings.storeSubtitle.trim()
        : settings.storeType.label;
    for (final line in ReceiptFormatter.wrapText(subtitle, w)) {
      bytes.addAll(generator.text(
        line,
        styles: const PosStyles(align: PosAlign.center),
      ));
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
        ReceiptFormatter.sanitize('Telp ${settings.storePhone}'),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));

    // Transaction Metadata
    final invNo = AppFormatters.generateInvoiceNumber(transaction.id);
    final kasir = settings.ownerName.trim().isEmpty
        ? 'ADMIN'
        : settings.ownerName.trim();
    bytes.addAll(generator.text('No   : $invNo'));
    bytes.addAll(
        generator.text('Kasir: ${ReceiptFormatter.sanitize(kasir)}'));
    bytes.addAll(generator.text(
        'Tgl  : ${ReceiptFormatter.formatDateReceipt(transaction.date)}'));
    if (transaction.customerName != null &&
        transaction.customerName!.trim().isNotEmpty) {
      bytes.addAll(generator.text(
          'Plg  : ${ReceiptFormatter.sanitize(transaction.customerName!)}'));
    }

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
    bytes.addAll(generator.text(
      'ITEM PEMBELIAN',
      styles: const PosStyles(bold: true),
    ));
    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));

    // Items
    var totalQty = 0;
    for (var i = 0; i < transaction.items.length; i++) {
      final item = transaction.items[i];
      totalQty += item.quantity;

      final tag = item.isWholesale ? ' (Grosir)' : '';
      for (final line
          in ReceiptFormatter.wrapText('${item.productName}$tag', w)) {
        bytes.addAll(generator.text(line, styles: const PosStyles(bold: true)));
      }

      final qtyPrice =
          '${item.quantity} x ${ReceiptFormatter.formatAmount(item.price)}';
      final subStr = ReceiptFormatter.formatAmount(item.subtotal);
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(qtyPrice, subStr, w)));

      if (item.discountAmount > 0) {
        final discLabel = item.discountType == DiscountType.percent
            ? '  Diskon ${item.discountValue}%'
            : '  Diskon';
        bytes.addAll(generator.text(
          ReceiptFormatter.leftRight(
            discLabel,
            '-${ReceiptFormatter.formatAmount(item.discountAmount)}',
            w,
          ),
        ));
      }

      if (i < transaction.items.length - 1) {
        bytes.addAll(generator.emptyLines(1));
      }
    }

    bytes.addAll(generator.text(ReceiptFormatter.singleLine(w)));
    bytes.addAll(generator.text(
      ReceiptFormatter.leftRight('Item ($totalQty pcs)',
          ReceiptFormatter.formatAmount(transaction.subtotal + transaction.totalDiscount), w),
    ));
    if (transaction.totalDiscount > 0) {
      bytes.addAll(generator.text(
        ReceiptFormatter.leftRight(
          'Total Diskon',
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

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));

    // Prominent TOTAL
    final halfW = (w ~/ 2);
    bytes.addAll(generator.text(
      ReceiptFormatter.leftRight(
        'TOTAL',
        ReceiptFormatter.formatAmount(transaction.total),
        halfW,
      ),
      styles: const PosStyles(
        bold: true,
        width: PosTextSize.size2,
        height: PosTextSize.size2,
      ),
    ));

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));

    // Payment & Status
    if (transaction.paymentMethod == PaymentMethod.cash) {
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Bayar Tunai',
        ReceiptFormatter.formatAmount(transaction.cashReceived ?? transaction.total),
        w,
      )));
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Kembalian',
        ReceiptFormatter.formatAmount(transaction.changeAmount ?? 0),
        w,
      )));
      bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
      bytes.addAll(generator.text(
        'STATUS : LUNAS',
        styles: const PosStyles(bold: true),
      ));
    } else if (transaction.paymentMethod == PaymentMethod.qris) {
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Bayar QRIS',
        ReceiptFormatter.formatAmount(transaction.total),
        w,
      )));
      bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
      bytes.addAll(generator.text(
        'STATUS : LUNAS',
        styles: const PosStyles(bold: true),
      ));
    } else {
      bytes.addAll(generator.text(ReceiptFormatter.leftRight(
        'Metode',
        'HUTANG',
        w,
      )));
      bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
      bytes.addAll(generator.text(
        'STATUS : HUTANG',
        styles: const PosStyles(bold: true),
      ));
    }

    // Transaction QR Code
    if (settings.qrPrintMode != QrPrintMode.off) {
      bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
      bytes.addAll(generator.text(
        'Scan Transaksi',
        styles: const PosStyles(align: PosAlign.center),
      ));
      final qrData =
          'TRX:$invNo\nTOTAL:${transaction.total}\nDATE:${transaction.localDate}';
      if (settings.qrPrintMode == QrPrintMode.rasterImage) {
        final qrImg = _renderQrImage(qrData, sizePx: 180);
        bytes.addAll(generator.imageRaster(qrImg, align: PosAlign.center));
      } else {
        bytes.addAll(generator.qrcode(
          qrData,
          align: PosAlign.center,
          size: QRSize.size5,
          cor: QRCorrection.M,
        ));
      }
    }

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));

    // Footer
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

    bytes.addAll(generator.feed(3));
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
        width: PosTextSize.size2,
      ),
    ));
    if (settings.storePhone.trim().isNotEmpty) {
      bytes.addAll(generator.text(
        ReceiptFormatter.sanitize('Telp ${settings.storePhone}'),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
    bytes.addAll(generator.text(
      'TAGIHAN HUTANG',
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size1,
      ),
    ));
    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));

    bytes.addAll(generator.text(ReceiptFormatter.leftRight('Pelanggan', customerName, w)));
    bytes.addAll(generator.text(ReceiptFormatter.leftRight(
      'Tanggal',
      ReceiptFormatter.formatDateReceipt(DateTime.now().toIso8601String()),
      w,
    )));
    bytes.addAll(generator.emptyLines(1));
    bytes.addAll(generator.text(
      'Total Tagihan',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.text(
      'Rp ${ReceiptFormatter.formatAmount(amount)}',
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
      ),
    ));
    bytes.addAll(generator.text(ReceiptFormatter.doubleLine(w)));
    bytes.addAll(generator.text(
      'Mohon segera dilunasi.',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.text(
      'Terima kasih.',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.feed(3));
    bytes.addAll(generator.cut(mode: PosCutMode.partial));
    return bytes;
  }

  static Future<img.Image?> _loadProcessedLogo(
    String path, {
    required int maxWidth,
  }) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      final resized = decoded.width > maxWidth
          ? img.copyResize(decoded, width: maxWidth)
          : img.Image.from(decoded);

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

  static img.Image _renderQrImage(String data, {int sizePx = 180}) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final moduleCount = qrImage.moduleCount;
    final quietZone = 2;
    final totalModules = moduleCount + quietZone * 2;
    final scale = (sizePx ~/ totalModules).clamp(2, 10);
    final rawSize = totalModules * scale;
    // Align width to a multiple of 8 for esc_pos_utils_plus imageRaster
    final finalSize = ((rawSize + 7) ~/ 8) * 8;
    final padOffset = (finalSize - rawSize) ~/ 2;

    final out = img.Image(width: finalSize, height: finalSize);
    img.fill(out, color: img.ColorRgb8(255, 255, 255));

    for (var y = 0; y < moduleCount; y++) {
      for (var x = 0; x < moduleCount; x++) {
        if (qrImage.isDark(y, x)) {
          final px = padOffset + (x + quietZone) * scale;
          final py = padOffset + (y + quietZone) * scale;
          img.fillRect(
            out,
            x1: px,
            y1: py,
            x2: px + scale - 1,
            y2: py + scale - 1,
            color: img.ColorRgb8(0, 0, 0),
          );
        }
      }
    }
    return out;
  }
}
