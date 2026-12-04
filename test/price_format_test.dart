import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/flutter_flow/flutter_flow_util.dart';

void main() {
  const nbsp = ' ';

  test('groups thousands with non-breaking spaces', () {
    expect(groupPriceDigits(999), '999');
    expect(groupPriceDigits(150000), '150${nbsp}000');
    expect(groupPriceDigits(1000000), '1${nbsp}000${nbsp}000');
  });

  test('drops kopecks (whole rubles only)', () {
    expect(groupPriceDigits(1500.5), '1${nbsp}500');
    expect(groupPriceDigits(1500.99), '1${nbsp}500');
  });

  test('negotiated price', () {
    expect(isNegotiatedPrice(null), isTrue);
    expect(isNegotiatedPrice(0), isTrue);
    expect(isNegotiatedPrice(1), isFalse);
  });
}
