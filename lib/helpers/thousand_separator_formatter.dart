import 'package:flutter/services.dart';

const rupiahInputFormatters = [ThousandSeparatorFormatter()];

String formatRupiahInput(num amount) =>
    ThousandSeparatorFormatter.format(amount.toStringAsFixed(0));

double? parseRupiahInput(String text) => double.tryParse(text.replaceAll('.', '').trim());

class ThousandSeparatorFormatter extends TextInputFormatter {
  const ThousandSeparatorFormatter();

  static final _nonDigit = RegExp(r'[^0-9]');

  static String format(String digits) {
    if (digits.startsWith('-')) return '-${format(digits.substring(1))}';
    final result = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) result.write('.');
      result.write(digits[i]);
    }
    return result.toString();
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(_nonDigit, '');
    final formatted = format(digits);

    // Pertahankan posisi seleksi terhadap digit, bukan jumlah titik.
    int offsetFor(int offset) {
      if (offset < 0 || offset >= newValue.text.length) return formatted.length;
      final before = newValue.text.substring(0, offset).replaceAll(_nonDigit, '').length;
      if (before == 0) return 0;
      final remaining = digits.length - before;
      final position = formatted.length - remaining - remaining ~/ 3;
      // Delete tepat sebelum titik harus bisa melewati pemisah.
      if (oldValue.text == formatted &&
          oldValue.selection.isCollapsed &&
          oldValue.selection.baseOffset == position &&
          formatted.startsWith('.', position)) {
        return position + 1;
      }
      return position;
    }

    return newValue.copyWith(
      text: formatted,
      selection: newValue.selection.copyWith(
        baseOffset: offsetFor(newValue.selection.baseOffset),
        extentOffset: offsetFor(newValue.selection.extentOffset),
      ),
      composing: TextRange.empty,
    );
  }
}
