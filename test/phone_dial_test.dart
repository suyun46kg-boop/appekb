import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/backend/phone_utils.dart';

void main() {
  test('russian numbers for dial and WhatsApp', () {
    expect(phoneDialDigits('8 (900) 123-45-67'), '79001234567');
    expect(phoneDialDigits('+7 900 123 45 67'), '79001234567');
    expect(phoneDialDigits('9001234567'), '79001234567');
  });

  test('kyrgyz +996 is not rewritten to +7', () {
    expect(phoneDialDigits('+996 507 508 174'), '996507508174');
    expect(phoneDialDigits('+996555123456'), '996555123456');
    // Как в базе иногда без плюса, но с кодом страны.
    expect(phoneDialDigits('996702841184'), '996702841184');
  });

  test('empty and odd input', () {
    expect(phoneDialDigits(''), '');
    expect(phoneDialDigits('---'), '');
  });
}
