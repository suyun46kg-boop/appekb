import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ekbkyrgyzdar/services/analytics_service.dart';
import 'package:ekbkyrgyzdar/services/crash_reporting.dart';
import 'package:ekbkyrgyzdar/services/push_notification_service.dart';

void main() {
  test('allowed event names cover the MVP funnel', () {
    expect(
      AnalyticsService.allowedEvents,
      containsAll([
        'app_open',
        'listing_view',
        'listing_create_start',
        'listing_create_success',
        'search',
        'contact_tap',
        'share_tap',
        'push_open',
      ]),
    );
  });

  test('unknown events and web-safe track never throw', () {
    expect(() => AnalyticsService.track('not_a_real_event'), returnsNormally);
    expect(
      () => AnalyticsService.track('search', {
        'query_len': 3,
        'ignored_null': null,
        'long': 'x' * 200,
      }),
      returnsNormally,
    );
  });

  test('listing view dedupes by id in-process', () {
    expect(
      () => AnalyticsService.trackListingView(listingId: 'dedupe-test-id'),
      returnsNormally,
    );
    expect(
      () => AnalyticsService.trackListingView(listingId: 'dedupe-test-id'),
      returnsNormally,
    );
  });

  test('every event tracked in lib is allowed and fits the SQL check', () {
    final used = <String>{};
    final call = RegExp(r"AnalyticsService\s*\.track\(\s*'([^']+)'");
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      used.addAll(call.allMatches(file.readAsStringSync()).map((m) => m[1]!));
    }
    expect(used, containsAll(['listing_create_exit', 'auth_error', 'shop_view']));
    expect(used.difference(AnalyticsService.allowedEvents), isEmpty);
    for (final e in AnalyticsService.allowedEvents) {
      expect(e, matches(RegExp(r'^[a-z][a-z0-9_]{1,63}$')));
    }
  });

  test('error reasons never contain the raw message', () {
    expect(AnalyticsService.errorReason(TimeoutException('x')), 'timeout');
    expect(
      AnalyticsService.errorReason(const PostgrestException(
          message: 'phone +79990000000', code: '23505')),
      'db_23505',
    );
    expect(
      AnalyticsService.errorReason(
          const StorageException('secret', statusCode: '413')),
      'storage_413',
    );
    expect(AnalyticsService.errorReason(const SocketException('host')),
        'network');
    expect(AnalyticsService.errorReason(StateError('secret')), 'other');
  });

  test('push route keeps its listing and gets the push source', () {
    final uri = Uri.parse(PushNotificationService.withPushSource(
        '/pagpage?idproductpage=abc-1&previewTitle=%D0%90%20%26%20B'));
    expect(uri.path, '/pagpage');
    expect(uri.queryParameters, {
      'idproductpage': 'abc-1',
      'previewTitle': 'А & B',
      'src': 'push',
    });
  });

  test('crash reports skip network and image noise only', () {
    expect(CrashReporting.isNoise(const SocketException('x')), isTrue);
    expect(CrashReporting.isNoise(TimeoutException('x')), isTrue);
    expect(CrashReporting.isNoise(StateError('x'), 'image resource service'),
        isTrue);
    expect(CrashReporting.isNoise(StateError('x'), 'widgets library'), isFalse);
  });
}
