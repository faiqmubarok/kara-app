import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/helpers/thousand_separator_formatter.dart';

void main() {
  const formatter = ThousandSeparatorFormatter();
  TextEditingValue edit(String text, int offset) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: offset),
  );

  test('Kursor mengikuti digit yang disisipkan saat posisi titik bergeser', () {
    final result = formatter.formatEditUpdate(edit('123.456', 1), edit('1923.456', 2));
    expect(result, edit('1.923.456', 3));
    expect(parseRupiahInput(result.text), 1923456);
  });

  test('Backspace dan Delete bisa melewati titik dari kedua arah', () {
    final withoutDot = edit('20000', 2);
    expect(formatter.formatEditUpdate(edit('20.000', 3), withoutDot), edit('20.000', 2));
    expect(formatter.formatEditUpdate(edit('20.000', 2), withoutDot), edit('20.000', 3));
  });

  test('Input bisa dikosongkan setelah menempel nominal jutaan', () {
    final pasted = formatter.formatEditUpdate(TextEditingValue.empty, edit('Rp 1.250.000', 12));
    expect(pasted, edit('1.250.000', 9));
    final cleared = formatter.formatEditUpdate(pasted, edit('', 0));
    expect(cleared, edit('', 0));
    expect(parseRupiahInput(cleared.text), isNull);
  });
}
