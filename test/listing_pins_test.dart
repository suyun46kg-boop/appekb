import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/listing_pins.dart';

void main() {
  String id(String s) => s;

  test('pinned go first by position, the rest keep their order', () {
    expect(
      pinnedFirst(['a', 'b', 'c', 'd', 'e'], {'d': 1, 'b': 2}, id),
      ['d', 'b', 'a', 'c', 'e'],
    );
  });

  test('no pins in the results - order unchanged', () {
    final items = ['a', 'b'];
    expect(pinnedFirst(items, {'x': 1}, id), same(items));
    expect(pinnedFirst(items, const {}, id), same(items));
  });

  test('feed layers: manual pin, share pin, fresh app, parse/old', () {
    final now = DateTime.utc(2026, 12, 10, 12);
    expect(
      feedLayerFor(
          origin: 'app', createdAt: now, pinPosition: 1, now: now),
      1,
    );
    expect(
      feedLayerFor(
          origin: 'app', createdAt: now, pinPosition: 1000, now: now),
      2,
    );
    expect(
      feedLayerFor(
          origin: 'app',
          createdAt: now.subtract(const Duration(days: 1)),
          now: now),
      3,
    );
    expect(
      feedLayerFor(
          origin: 'parse',
          createdAt: now.subtract(const Duration(hours: 1)),
          now: now),
      4,
    );
    expect(
      feedLayerFor(
          origin: 'app',
          createdAt: now.subtract(const Duration(days: 4)),
          now: now),
      4,
    );
  });
}
