import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/backend/supabase/supabase.dart';
import 'package:ekbkyrgyzdar/components/ekb_listing_card.dart';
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

  test('listing card drops kopecks the same way (no rounding up)', () {
    final card = EkbListingCard.fromListingsRow(ListingsRow({'price': 1500.99}));
    expect(card.priceText, '1500');
  });
}
