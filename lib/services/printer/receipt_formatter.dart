import 'package:intl/intl.dart';

class ReceiptFormatter {
  ReceiptFormatter._();

  static final NumberFormat _currencyNoSymbol = NumberFormat.decimalPattern('id_ID');

  static String formatAmount(num value) => _currencyNoSymbol.format(value);

  /// Strips non-ASCII/emoji characters so cheap CP437/ASCII thermal printers
  /// never print garbled multi-byte UTF-8 glyphs.
  static String sanitize(String input) {
    final replaced = input
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('\u00A0', ' ');
    final buffer = StringBuffer();
    for (final rune in replaced.runes) {
      if (rune >= 0x20 && rune <= 0x7E) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString().trim();
  }

  static String singleLine(int width) => '-' * width;

  static String doubleLine(int width) => '=' * width;

  static String leftRight(String left, String right, int width) {
    final cleanLeft = sanitize(left);
    final cleanRight = sanitize(right);
    if (cleanRight.length >= width) {
      return cleanRight.substring(0, width);
    }
    final maxLeft = (width - cleanRight.length - 1).clamp(0, width);
    final trimmedLeft =
        cleanLeft.length > maxLeft ? cleanLeft.substring(0, maxLeft) : cleanLeft;
    final spaces = (width - trimmedLeft.length - cleanRight.length).clamp(1, width);
    return '$trimmedLeft${' ' * spaces}$cleanRight';
  }

  static List<String> wrapText(String text, int maxWidth) {
    final clean = sanitize(text);
    if (clean.isEmpty) return const [''];
    if (clean.length <= maxWidth) return [clean];

    final words = clean.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';

    for (final word in words) {
      if (word.isEmpty) continue;
      final candidate = current.isEmpty ? word : '$current $word';
      if (candidate.length <= maxWidth) {
        current = candidate;
      } else {
        if (current.isNotEmpty) lines.add(current);
        if (word.length > maxWidth) {
          var remaining = word;
          while (remaining.length > maxWidth) {
            lines.add(remaining.substring(0, maxWidth));
            remaining = remaining.substring(maxWidth);
          }
          current = remaining;
        } else {
          current = word;
        }
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  static String formatDateReceipt(String isoDate) {
    final dt = (DateTime.tryParse(isoDate) ?? DateTime.now()).toLocal();
    return '${dt.day.toString().padLeft(2, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }

  static String formatDateCompact(String isoDate) {
    final dt = (DateTime.tryParse(isoDate) ?? DateTime.now()).toLocal();
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '$yy '
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }
}
