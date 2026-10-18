import 'package:flutter/services.dart';

/// Placeholder shown in phone fields, matches [formatPhone] output.
const kPhoneHint = '900 000-00-00';

final _nonDigits = RegExp(r'\D');

/// Normalizes user input to the 10 national digits used as the login
/// (strips spaces, dashes and a leading +7 / 8 from pasted numbers).
String phoneDigits(String input) {
  var digits = input.replaceAll(_nonDigits, '');
  if (digits.length == 11 &&
      (digits.startsWith('7') || digits.startsWith('8'))) {
    digits = digits.substring(1);
  }
  return digits;
}

/// Login only checks the length so accounts created before the leading-9
/// rule existed can still sign in; registration requires a mobile number.
bool isValidPhone(String input, {bool requireMobile = true}) {
  final digits = phoneDigits(input);
  if (digits.length != 10) return false;
  return !requireMobile || digits.startsWith('9');
}

/// `9123456789` -> `912 345-67-89` (partial input is formatted as typed).
String formatPhone(String digits) {
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i == 3) b.write(' ');
    if (i == 6 || i == 8) b.write('-');
    b.write(digits[i]);
  }
  return b.toString();
}

/// Accepts digits only (typed or pasted, with or without +7 / 8),
/// caps input at 10 digits and applies the `900 000-00-00` mask.
class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawDigits = newValue.text.replaceAll(_nonDigits, '');
    final digits = phoneDigits(newValue.text);
    if (digits.length > 10) return oldValue;

    final formatted = formatPhone(digits);

    // Keep the caret after the same digit it was after before formatting.
    final caret = newValue.selection.end.clamp(0, newValue.text.length);
    var digitsBeforeCaret =
        newValue.text.substring(0, caret).replaceAll(_nonDigits, '').length -
            (rawDigits.length - digits.length);
    if (digitsBeforeCaret < 0) digitsBeforeCaret = 0;

    var offset = 0;
    var seen = 0;
    while (offset < formatted.length && seen < digitsBeforeCaret) {
      final ch = formatted[offset];
      if (ch != ' ' && ch != '-') seen++;
      offset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
