enum StoreType {
  warungKopi('warung_kopi', 'Warung Kopi'),
  warungMadura('warung_madura', 'Warung Madura'),
  warteg('warteg', 'Warteg (Warung Tegal)'),
  kelontong('kelontong', 'Toko Kelontong');

  const StoreType(this.code, this.label);
  final String code;
  final String label;

  static StoreType fromCode(String? code) {
    return StoreType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => StoreType.kelontong,
    );
  }
}

enum ReceiptPaperSize {
  mm58('58mm', 32),
  mm80('80mm', 48);

  const ReceiptPaperSize(this.code, this.charsPerLine);
  final String code;
  final int charsPerLine;

  static ReceiptPaperSize fromCode(String? code) {
    return code == '80mm' ? ReceiptPaperSize.mm80 : ReceiptPaperSize.mm58;
  }
}

enum QrPrintMode {
  nativeEscPos('native', 'Native ESC/POS (Cepat)'),
  rasterImage('raster', 'Gambar Raster (Printer Murah)'),
  off('off', 'Matikan QR Code');

  const QrPrintMode(this.code, this.label);
  final String code;
  final String label;

  static QrPrintMode fromCode(String? code) {
    return QrPrintMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => QrPrintMode.nativeEscPos,
    );
  }
}

class AppSettings {
  const AppSettings({
    this.storeName = 'Warung Saya',
    this.storeSubtitle = '',
    this.storeAddress = 'Jl. Utama No. 1',
    this.storePhone = '',
    this.storeType = StoreType.kelontong,
    this.ownerName = 'Pemilik',
    this.taxPercent = 0,
    this.printReceipt = false,
    this.darkMode = false,
    this.footerNote = 'Terima kasih sudah berbelanja!',
    this.instagramHandle = '',
    this.paperSize = ReceiptPaperSize.mm58,
    this.printerName = '',
    this.printerMac = '',
    this.logoPath = '',
    this.qrPrintMode = QrPrintMode.nativeEscPos,
  });

  final String storeName;
  final String storeSubtitle;
  final String storeAddress;
  final String storePhone;
  final StoreType storeType;
  final String ownerName;
  final int taxPercent;
  final bool printReceipt;
  final bool darkMode;
  final String footerNote;
  final String instagramHandle;
  final ReceiptPaperSize paperSize;
  final String printerName;
  final String printerMac;
  final String logoPath;
  final QrPrintMode qrPrintMode;

  AppSettings copyWith({
    String? storeName,
    String? storeSubtitle,
    String? storeAddress,
    String? storePhone,
    StoreType? storeType,
    String? ownerName,
    int? taxPercent,
    bool? printReceipt,
    bool? darkMode,
    String? footerNote,
    String? instagramHandle,
    ReceiptPaperSize? paperSize,
    String? printerName,
    String? printerMac,
    String? logoPath,
    QrPrintMode? qrPrintMode,
  }) {
    return AppSettings(
      storeName: storeName ?? this.storeName,
      storeSubtitle: storeSubtitle ?? this.storeSubtitle,
      storeAddress: storeAddress ?? this.storeAddress,
      storePhone: storePhone ?? this.storePhone,
      storeType: storeType ?? this.storeType,
      ownerName: ownerName ?? this.ownerName,
      taxPercent: taxPercent ?? this.taxPercent,
      printReceipt: printReceipt ?? this.printReceipt,
      darkMode: darkMode ?? this.darkMode,
      footerNote: footerNote ?? this.footerNote,
      instagramHandle: instagramHandle ?? this.instagramHandle,
      paperSize: paperSize ?? this.paperSize,
      printerName: printerName ?? this.printerName,
      printerMac: printerMac ?? this.printerMac,
      logoPath: logoPath ?? this.logoPath,
      qrPrintMode: qrPrintMode ?? this.qrPrintMode,
    );
  }

  Map<String, String> toSettingsMap() => {
        'storeName': storeName,
        'storeSubtitle': storeSubtitle,
        'storeAddress': storeAddress,
        'storePhone': storePhone,
        'storeType': storeType.code,
        'ownerName': ownerName,
        'taxPercent': taxPercent.toString(),
        'printReceipt': printReceipt.toString(),
        'darkMode': darkMode.toString(),
        'footerNote': footerNote,
        'instagramHandle': instagramHandle,
        'paperSize': paperSize.code,
        'printerName': printerName,
        'printerMac': printerMac,
        'logoPath': logoPath,
        'qrPrintMode': qrPrintMode.code,
      };

  factory AppSettings.fromSettingsMap(Map<String, String> map) {
    bool parseBool(String? v) => v == 'true' || v == '1';
    final rawTheme = map['theme'];
    final dark = map.containsKey('darkMode')
        ? parseBool(map['darkMode'])
        : rawTheme == 'dark';

    return AppSettings(
      storeName: map['storeName'] ?? 'Warung Saya',
      storeSubtitle: map['storeSubtitle'] ?? '',
      storeAddress: map['storeAddress'] ?? 'Jl. Utama No. 1',
      storePhone: map['storePhone'] ?? '',
      storeType: StoreType.fromCode(map['storeType']),
      ownerName: map['ownerName'] ?? 'Pemilik',
      taxPercent: int.tryParse(map['taxPercent'] ?? '0') ?? 0,
      printReceipt: parseBool(map['printReceipt']),
      darkMode: dark,
      footerNote: map['footerNote'] ?? 'Terima kasih sudah berbelanja!',
      instagramHandle: map['instagramHandle'] ?? '',
      paperSize: ReceiptPaperSize.fromCode(map['paperSize']),
      printerName: map['printerName'] ?? '',
      printerMac: map['printerMac'] ?? '',
      logoPath: map['logoPath'] ?? '',
      qrPrintMode: QrPrintMode.fromCode(map['qrPrintMode']),
    );
  }
}
