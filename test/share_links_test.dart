import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/share_links.dart';

void main() {
  const id = '3f2b8c4e-1a2b-4c3d-9e8f-0a1b2c3d4e5f';

  test('share link carries the listing id for «5 friends»', () {
    expect(ekbListingShareLink(id),
        kListingLinksLive ? 'https://ekbkyrgyz.site/l/$id' : '$kAppDownloadLink/?s=share&l=$id');
  });

  test('share text: title, price, link', () {
    final text =
        ekbListingShareText(title: 'Квартира 2к', price: '45 000 ₽', listingId: id);
    expect(text.split('\n'), ['Квартира 2к — 45 000 ₽', ekbListingShareLink(id)]);
  });
}
