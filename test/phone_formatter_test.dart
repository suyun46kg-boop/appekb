import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/backend/phone_utils.dart';

TextEditingValue _v(String text, [int? caret]) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret ?? text.length),
    );

TextEditingValue _fmt(TextEditingValue oldV, TextEditingValue newV) =>
    RuPhoneInputFormatter().formatEditUpdate(oldV, newV);

void main() {
  test('typing at the end formats and keeps caret at the end', () {
    final r = _fmt(_v('(908) 919-79-0'), _v('(908) 919-79-09'));
    expect(r.text, '(908) 919-79-09');
    expect(r.selection.baseOffset, r.text.length);
  });

  test('typing digit by digit from empty', () {
    var value = _v('');
    for (final d in '9089197909'.split('')) {
      value = _fmt(value, _v(value.text + d));
    }
    expect(value.text, '(908) 919-79-09');
  });

  test('paste full number with 8 prefix', () {
    final r = _fmt(_v(''), _v('89089197909'));
    expect(r.text, '(908) 919-79-09');
    expect(r.selection.baseOffset, r.text.length);
  });

  test('paste +7 number with spaces', () {
    final r = _fmt(_v(''), _v('+7 908 919 79 09'));
    expect(r.text, '(908) 919-79-09');
  });

  test('backspace right after a dash deletes the digit before it', () {
    // '(908) 919-79-09', caret after '919-' (index 10), user deletes '-'.
    final old = _v('(908) 919-79-09', 10);
    final edited = _v('(908) 91979-09', 9);
    final r = _fmt(old, edited);
    expect(r.text, '(908) 917-90-9');
    // caret right after the remaining '1' of '91'
    expect(r.text.substring(0, r.selection.baseOffset), '(908) 91');
  });

  test('editing a digit in the middle keeps the caret there', () {
    // Replace '1' in 919 with '2': delete then type, caret mid-number.
    final old = _v('(908) 99-79-09', 7); // after '(908) 9'
    final edited = _v('(908) 929-79-09', 8);
    final r = _fmt(old, edited);
    expect(r.text, '(908) 929-79-09');
    expect(r.text.substring(0, r.selection.baseOffset), '(908) 92');
  });

  test('never more than 10 digits', () {
    final r = _fmt(_v('(908) 919-79-09'), _v('(908) 919-79-091'));
    expect(r.text, '(908) 919-79-09');
  });

  test('digit typed into the middle of a full number is rejected', () {
    final r = _fmt(_v('(908) 919-79-09', 7), _v('(908) 9519-79-09', 8));
    expect(r.text, '(908) 919-79-09');
  });

  test('8-800 number: insert in the middle keeps the leading 8', () {
    final r = _fmt(_v('(800) 555-35-35', 3), _v('(8010) 555-35-35', 4));
    expect(r.text, '(800) 555-35-35');
  });

  test('deleting a selected separator range keeps all digits', () {
    const old = TextEditingValue(
      text: '(908) 919-79-09',
      selection: TextSelection(baseOffset: 4, extentOffset: 6),
    );
    final r = _fmt(old, _v('(908919-79-09', 4));
    expect(r.text, '(908) 919-79-09');
    expect(r.selection.baseOffset, 4);
  });
}
