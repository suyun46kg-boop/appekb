import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ekbkyrgyzdar/components/ekb_bottom_nav.dart';
import 'package:ekbkyrgyzdar/components/ekb_navigation_rail.dart';

void main() {
  void noop() {}

  for (final rail in [false, true]) {
    testWidgets('кнопка уведомлений вместо поиска (rail: $rail)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      var taps = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: rail
              ? EkbNavigationRail(
                  currentIndex: 0,
                  onHomeTap: noop,
                  onNotificationsTap: () => taps++,
                  onCreateTap: noop,
                  onListingsTap: noop,
                  onProfileTap: noop,
                  homeLabel: 'Главная',
                  notificationsLabel: 'Уведомления',
                  createLabel: 'Объявление',
                  listingsLabel: 'Нравится',
                  profileLabel: 'Профиль',
                )
              : null,
          bottomNavigationBar: rail
              ? null
              : EkbBottomNavBar(
                  currentIndex: 0,
                  onHomeTap: noop,
                  onNotificationsTap: () => taps++,
                  onCreateTap: noop,
                  onListingsTap: noop,
                  onProfileTap: noop,
                  homeLabel: 'Главная',
                  notificationsLabel: 'Уведомления',
                  createLabel: 'Объявление',
                  listingsLabel: 'Нравится',
                  profileLabel: 'Профиль',
                ),
        ),
      ));

      expect(find.byIcon(Icons.search_rounded), findsNothing);

      // Подпись сжалась, но не сдвинула кнопку относительно соседних.
      double baseline(String label) {
        final box = tester.renderObject<RenderBox>(find.text(label));
        return box.localToGlobal(Offset(0, box.size.height * 0.8)).dy;
      }

      final long = tester.getRect(find.text('Уведомления'));
      final short = tester.getRect(find.text('Нравится'));
      expect(long.height, lessThan(short.height));
      if (!rail) {
        expect(baseline('Уведомления'), closeTo(baseline('Нравится'), 0.1));
        expect(
          tester.getCenter(find.byIcon(Icons.notifications_none_rounded)).dy,
          closeTo(
              tester.getCenter(find.byIcon(Icons.favorite_border_rounded)).dy,
              0.1),
        );
      }
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
