import 'package:flutter/services.dart';

/// Номера телефонов в формате +7: 10 цифр после кода страны.

/// Десять цифр номера без кода страны из любого ввода:
/// «8 908 919-79-09», «+7(908)…», «9089197909».
String phoneDigits10(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 11 && (digits[0] == '7' || digits[0] == '8')) {
    digits = digits.substring(1);
  }
  return digits.length > 10 ? digits.substring(0, 10) : digits;
}

/// «9089197909» → «(908) 919-79-09»; неполный номер форматируется частично.
String formatPhoneMask(String digits10) {
  final d = digits10;
  final b = StringBuffer();
  for (var i = 0; i < d.length; i++) {
    if (i == 0) b.write('(');
    if (i == 3) b.write(') ');
    if (i == 6 || i == 8) b.write('-');
    b.write(d[i]);
  }
  return b.toString();
}

/// Единый формат для базы: «+79089197909».
String phoneToStorage(String digits10) => '+7$digits10';

/// Цифры для звонка и WhatsApp (`tel:` / `wa.me`).
///
/// Российские: `8…` / 10 цифр → код `7`. Кыргызские `+996…` и любые другие
/// международные — как есть, без подмены на +7 (раньше страница объявления
/// обрезала номер до 10 цифр и ставила 7 впереди).
String phoneDialDigits(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return '';
  // Кыргызстан и прочие коды длиннее одной цифры — не трогаем.
  if (d.startsWith('996')) return d;
  if (d.length == 11 && d.startsWith('8')) d = '7${d.substring(1)}';
  if (d.length == 10) d = '7$d';
  return d;
}

/// Маска ввода «(908) 919-79-09»: только цифры, не больше 10.
/// Курсор привязан к цифрам: можно исправить цифру в середине номера,
/// а Backspace сразу после «)» или «-» стирает цифру перед курсором.
class RuPhoneInputFormatter extends TextInputFormatter {
  static final _nonDigit = RegExp(r'[^0-9]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(_nonDigit, '');
    final caret = newValue.selection.isValid
        ? newValue.selection.end.clamp(0, newValue.text.length)
        : newValue.text.length;
    // Сколько цифр стоит перед курсором.
    var before =
        newValue.text.substring(0, caret).replaceAll(_nonDigit, '').length;
    final oldDigits = oldValue.text.replaceAll(_nonDigit, '');
    // Стёрли только разделитель (не выделение) — стираем цифру перед курсором.
    if (oldValue.selection.isCollapsed &&
        newValue.text.length < oldValue.text.length &&
        digits == oldDigits &&
        before > 0) {
      digits = digits.substring(0, before - 1) + digits.substring(before);
      before--;
    }
    // Номер уже полный, а цифру вписали не в конец — оставляем как было,
    // иначе молча пропадала другая цифра (у 8-800 — первая).
    if (oldDigits.length >= 10 &&
        digits.length > 10 &&
        before < digits.length) {
      return oldValue;
    }
    // Вставка номера целиком с 8/7 впереди.
    if (digits.length == 11 && (digits[0] == '7' || digits[0] == '8')) {
      digits = digits.substring(1);
      if (before > 0) before--;
    }
    if (digits.length > 10) digits = digits.substring(0, 10);
    if (before > digits.length) before = digits.length;
    final text = formatPhoneMask(digits);
    var offset = 0;
    for (var seen = 0; offset < text.length && seen < before; offset++) {
      final c = text.codeUnitAt(offset);
      if (c >= 48 && c <= 57) seen++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
