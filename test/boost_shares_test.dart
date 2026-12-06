import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/boost_shares.dart';

void main() {
  final t0 = DateTime(2026, 12, 7, 12);

  test('first share counts, a dismissed one does not', () {
    expect(shouldCountShare(dismissed: false, lastCounted: null, now: t0),
        isTrue);
    expect(shouldCountShare(dismissed: true, lastCounted: null, now: t0),
        isFalse);
  });

  test('not more often than once per cooldown', () {
    expect(
        shouldCountShare(
            dismissed: false,
            lastCounted: t0,
            now: t0.add(const Duration(seconds: 2))),
        isFalse);
    expect(
        shouldCountShare(
            dismissed: false,
            lastCounted: t0,
            now: t0.add(kShareCountCooldown)),
        isTrue);
  });
}
