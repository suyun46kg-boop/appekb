import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/listing_photos.dart';

void main() {
  test('cover first, then the rest in order', () {
    expect(listingPhotoUrls('a', ['a', 'b', 'c']), ['a', 'b', 'c']);
  });

  test('old listing with only img', () {
    expect(listingPhotoUrls('a', null), ['a']);
    expect(listingPhotoUrls('a', const []), ['a']);
  });

  test('no photos at all', () {
    expect(listingPhotoUrls(null, null), isEmpty);
    expect(listingPhotoUrls('  ', ['']), isEmpty);
  });

  test('duplicates and blanks dropped, at most 5', () {
    expect(
      listingPhotoUrls('a', ['b', 'b', ' ', 'c', 'd', 'e', 'f']),
      ['a', 'b', 'c', 'd', 'e'],
    );
  });

  test('cover missing but images present', () {
    expect(listingPhotoUrls('', ['x', 'y']), ['x', 'y']);
  });

  test('old app replaced the cover: img always comes first', () {
    expect(listingPhotoUrls('new', ['old', 'b']), ['new', 'old', 'b']);
  });
}
