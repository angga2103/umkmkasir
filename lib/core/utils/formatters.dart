import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _numberFormat = NumberFormat.decimalPattern('id_ID');

  static String rupiah(num amount) => _rupiahFormat.format(amount);

  static String number(num value) => _numberFormat.format(value);

  /// Formats a DateTime in the device's local timezone as `yyyy-MM-dd`.
  /// Fixes the UTC shift bug where midnight..07:00 WIB shifted to yesterday.
  static String localDayKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Parses an ISO date string and returns its local `yyyy-MM-dd` day key.
  static String localDayKeyFromIso(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso.length >= 10 ? iso.substring(0, 10) : iso;
    return localDayKey(parsed);
  }

  static String dateShort(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  static String dateShortFromIso(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return dateShort(parsed);
  }

  static String dateTimeShort(DateTime dt) {
    final local = dt.toLocal();
    return '${dateShort(local)} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  static String dateTimeShortFromIso(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return dateTimeShort(parsed);
  }

  static String dateLong(DateTime dt) {
    final local = dt.toLocal();
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return '${days[local.weekday - 1]}, ${local.day} ${months[local.month - 1]} ${local.year}';
  }

  static String weekdayShort(DateTime dt) {
    const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    return days[dt.toLocal().weekday - 1];
  }

  static String monthYearLong(DateTime dt) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    final local = dt.toLocal();
    return '${months[local.month - 1]} ${local.year}';
  }

  static List<DateTime> lastNDays(int n, {DateTime? now}) {
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    return List.generate(
      n,
      (i) => today.subtract(Duration(days: n - 1 - i)),
    );
  }

  static String formatWhatsAppNumber(String phone) {
    var cleaned = phone.replaceAll(RegExp(r'\D'), '');
    if (cleaned.startsWith('0')) {
      cleaned = '62${cleaned.substring(1)}';
    } else if (cleaned.startsWith('8')) {
      cleaned = '62$cleaned';
    }
    return cleaned;
  }

  static String generateInvoiceNumber(String id) {
    final clean = id.replaceAll(RegExp(r'[^0-9a-zA-Z]'), '');
    final slice = clean.length >= 8 ? clean.substring(0, 8) : clean;
    final parsed = int.tryParse(slice, radix: 36) ?? clean.hashCode.abs();
    final numVal = parsed % 99999999;
    return 'INV${numVal.toString().padLeft(8, '0')}';
  }
}
