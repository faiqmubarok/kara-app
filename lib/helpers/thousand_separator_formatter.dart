import 'package:flutter/services.dart';

class ThousandSeparatorFormatter extends TextInputFormatter {
  const ThousandSeparatorFormatter();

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
    final formatted = format(newValue.text.replaceAll('.', ''));
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
