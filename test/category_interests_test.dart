import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ekbkyrgyzdar/backend/category_utils.dart';
import 'package:ekbkyrgyzdar/services/category_interests.dart';
import 'package:ekbkyrgyzdar/services/category_subscriptions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rootOf returns known root without parent map', () {
    expect(CategoryParents.rootOf(3), 3);
    expect(CategoryParents.rootOf(null), isNull);
  });

  test('unsubscribing marks category as interest opt-out', () async {
    SharedPreferences.setMockInitialValues({
      'category_subscriptions': ['3', '1'],
    });

    await CategorySubscriptions.toggle(3, subscribed: false);

    final remaining = await CategorySubscriptions.load();
    final optOuts = await CategorySubscriptions.loadOptOuts();
    expect(remaining, {1});
    expect(optOuts, contains(3));
  });

  test('subscribing again clears interest opt-out', () async {
    SharedPreferences.setMockInitialValues({
      'category_subscriptions': <String>[],
      'category_interest_opt_outs': ['2'],
    });

    await CategorySubscriptions.toggle(2, subscribed: true);

    final optOuts = await CategorySubscriptions.loadOptOuts();
    expect(await CategorySubscriptions.load(), {2});
    expect(optOuts.contains(2), isFalse);
  });

  test('activeIds drops expired local interests', () async {
    final past = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final future = DateTime.now().toUtc().add(const Duration(days: 2));
    SharedPreferences.setMockInitialValues({
      'category_interests_v1': jsonEncode({
        '3': past.toIso8601String(),
        '1': future.toIso8601String(),
      }),
    });

    expect(await CategoryInterests.activeIds(), {1});
  });
}
