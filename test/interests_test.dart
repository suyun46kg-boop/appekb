import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/interests_service.dart';

void main() {
  test('no interests until a category is viewed 3 times', () {
    expect(topInterests([1, 2, 1]), isEmpty);
    expect(topInterests([1, 2, 1, 1]), [1]);
  });

  test('more views first, ties go to the more recent', () {
    // newest first
    final views = [3, 2, 3, 2, 3, 2, 5, 5, 5, 5];
    expect(topInterests(views), [5, 3]);
    expect(topInterests([2, 3, 2, 3, 2, 3]), [2, 3]);
  });

  test('max limits the result', () {
    expect(topInterests([1, 1, 1, 2, 2, 2, 3, 3, 3], max: 1), [1]);
  });
}
