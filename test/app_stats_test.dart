import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/app_stats_service.dart';

void main() {
  test('app stats from database row trims text fields', () {
    final s = AppStats.fromMap({
      'users_text': ' 1 500+ ',
      'listings_text': '320',
      'new_week_text': ' 48 ',
      'views_week_text': '12 000',
    });
    expect(s.usersText, '1 500+');
    expect(s.listingsText, '320');
    expect(s.newWeekText, '48');
    expect(s.viewsWeekText, '12 000');
    expect(s.hasAnyValue, isTrue);
  });

  test('empty row is treated as no stats to show', () {
    final s = AppStats.fromMap({
      'users_text': '  ',
      'listings_text': null,
      'new_week_text': '',
      'views_week_text': '',
    });
    expect(s.hasAnyValue, isFalse);
  });

  test('missing keys do not throw', () {
    final s = AppStats.fromMap(const {});
    expect(s.usersText, '');
    expect(s.hasAnyValue, isFalse);
  });

  test('no Supabase / no table -> null, never throws', () async {
    expect(await fetchAppStats(), isNull);
  });
}
