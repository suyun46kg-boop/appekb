import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ekbkyrgyzdar/services/boost_progress.dart';

void main() {
  group('share target', () {
    test('messengers count', () {
      for (final raw in [
        'org.telegram.messenger',
        'com.whatsapp',
        'com.instagram.android',
        'com.vkontakte.android',
        'com.viber.voip',
        'com.google.android.apps.messaging',
        'net.whatsapp.WhatsApp.ShareExtension',
        'ph.telegra.Telegraph.Share',
        'com.apple.UIKit.activity.Message',
      ]) {
        expect(shareTargetCounts(ShareResultStatus.success, raw), isTrue,
            reason: raw);
      }
    });

    test('copy, notes, files and cancel do not count', () {
      for (final raw in [
        'com.apple.UIKit.activity.CopyToPasteboard',
        'com.apple.mobilenotes.SharingExtension',
        'com.google.android.apps.docs',
        'com.android.bluetooth',
      ]) {
        expect(shareTargetCounts(ShareResultStatus.success, raw), isFalse,
            reason: raw);
      }
      expect(shareTargetCounts(ShareResultStatus.dismissed, ''), isFalse);
    });

    test('unknown target on some Android phones - time decides', () {
      expect(shareTargetCounts(ShareResultStatus.unavailable, ''), isTrue);
      expect(shareTargetCounts(ShareResultStatus.success, ' '), isTrue);
    });
  });

  test('disabled in the admin panel -> no block', () {
    expect(BoostProgress.fromMap({'enabled': false}), isNull);
    expect(BoostProgress.fromMap({}), isNull);
  });

  test('progress from the server', () {
    final p = BoostProgress.fromMap({
      'enabled': true,
      'shares': 2,
      'needed': 5,
      'boosted_at': null,
      'next_boost_at': null,
    })!;
    expect(p.shares, 2);
    expect(p.needed, 5);
    expect(p.isComplete, isFalse);
    expect(p.boostedAt, isNull);
  });

  test('shares never exceed needed, odd needed is rejected', () {
    final p = BoostProgress.fromMap({'enabled': true, 'shares': 9, 'needed': 5})!;
    expect(p.shares, 5);
    expect(p.isComplete, isTrue);
    expect(BoostProgress.fromMap({'enabled': true, 'shares': 1, 'needed': 0}),
        isNull);
  });

  test('boost dates are parsed', () {
    final p = BoostProgress.fromMap({
      'enabled': true,
      'shares': 0,
      'needed': 5,
      'boosted_at': '2026-12-07T10:00:00+00:00',
      'next_boost_at': '2026-12-14T10:00:00+00:00',
    })!;
    expect(p.boostedAt!.toUtc(), DateTime.utc(2026, 12, 7, 10));
    expect(p.nextBoostAt!.toUtc(), DateTime.utc(2026, 12, 14, 10));
  });
}
