import 'package:ekbkyrgyzdar/components/ekb_bottom_nav.dart';
import 'package:ekbkyrgyzdar/components/nav_label.dart';
import 'package:ekbkyrgyzdar/flutter_flow/internationalization.dart';
import 'package:ekbkyrgyzdar/notifications/notifications_widget.dart';
import 'package:ekbkyrgyzdar/services/notifications_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: const [
        FFLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

final _now = DateTime.now();

FeedItem _listing(String id, Duration ago) => FeedItem(
      kind: FeedKind.listing,
      id: id,
      listingId: id,
      title: 'Квартира $id',
      createdAt: _now.subtract(ago),
      price: 25000,
      city: 'Екатеринбург',
      categoryId: 3,
    );

FeedItem _reply(Duration ago) => FeedItem(
      kind: FeedKind.reply,
      id: 'c1',
      listingId: 'l9',
      title: 'Койка на Уралмаше',
      createdAt: _now.subtract(ago),
      categoryId: 3,
      userName: 'Айбек',
      text: 'Ооба, бош',
    );

void _serve(List<FeedItem> items, {bool complete = true}) =>
    NotificationsFeed.loader =
        () async => (items: items, complete: complete);

Future<void> _open(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 700);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(const NotificationsWidget()));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 7));
}

void main() {
  setUp(() {
    NotificationsFeed.reset();
    SharedPreferences.setMockInitialValues({});
  });

  test('первый запуск без точки, новое — с точкой, открыли — погасла',
      () async {
    _serve([_listing('a', const Duration(hours: 5))]);
    await NotificationsFeed.refresh();
    expect(NotificationsFeed.hasNew.value, isFalse);

    _serve([
      _listing('a', const Duration(hours: 5)),
      _listing('b', const Duration(minutes: 5)),
    ]);
    // Чаще раза в 2 минуты сервер не дёргаем.
    await NotificationsFeed.refresh();
    expect(NotificationsFeed.hasNew.value, isFalse);
    await NotificationsFeed.refresh(force: true);
    expect(NotificationsFeed.hasNew.value, isTrue);
    expect(NotificationsFeed.items.value!.first.id, 'b');

    await NotificationsFeed.markSeen();
    expect(NotificationsFeed.hasNew.value, isFalse);
    await NotificationsFeed.refresh(force: true);
    expect(NotificationsFeed.hasNew.value, isFalse);
  });

  test('загрузилось не всё — просмотренным не отмечаем', () async {
    SharedPreferences.setMockInitialValues({
      'notifications_seen_at':
          _now.subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
    });
    _serve([_listing('b', const Duration(minutes: 5))], complete: false);
    await NotificationsFeed.refresh();
    await NotificationsFeed.markSeen();
    expect(NotificationsFeed.hasNew.value, isTrue);
  });

  test('ошибка сети не роняет и не стирает ленту', () async {
    _serve([_listing('a', const Duration(hours: 5))]);
    expect(await NotificationsFeed.refresh(), isTrue);
    NotificationsFeed.loader = () async => throw Exception('offline');
    expect(await NotificationsFeed.refresh(force: true), isFalse);
    expect(NotificationsFeed.items.value, hasLength(1));
  });

  test('разбор комментария с вложенным объявлением', () {
    final row = {
      'id': 'c1',
      'listing_id': 'l1',
      'user_id': 'u2',
      'user_name': 'Айбек',
      'text': 'Бош?',
      'created_at': '2026-12-31T10:00:00Z',
      'listings': {'id': 'l1', 'title': 'Комната', 'img': null},
    };
    final item = FeedItem.fromComment(row, FeedKind.comment)!;
    expect((item.listingId, item.title, item.text), ('l1', 'Комната', 'Бош?'));
    // Объявление уже удалили или скрыли — открывать нечего.
    expect(
        FeedItem.fromComment({...row, 'listings': null}, FeedKind.comment),
        isNull);
  });

  testWidgets('лента показывает новое и гасит точку', (tester) async {
    SharedPreferences.setMockInitialValues({
      'notifications_seen_at':
          _now.subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
    });
    _serve([
      _listing('a', const Duration(minutes: 5)),
      _reply(const Duration(minutes: 40)),
      _listing('b', const Duration(hours: 3)),
    ]);
    await _open(tester);
    expect(find.text('Вам ответили'), findsOneWidget);
    expect(find.text('Айбек: Ооба, бош'), findsOneWidget);
    expect(find.text('3 ч'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Новое\$', multiLine: true)),
        findsNWidgets(2));
    expect(NotificationsFeed.hasNew.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('новое при открытой ленте видно сразу и без точки',
      (tester) async {
    _serve([_listing('a', const Duration(hours: 3))]);
    await _open(tester);
    _serve([
      _listing('a', const Duration(hours: 3)),
      _listing('b', const Duration(minutes: 1)),
    ]);
    await NotificationsFeed.refresh(force: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Квартира b'), findsOneWidget);
    expect(NotificationsFeed.hasNew.value, isFalse);
  });

  testWidgets('без категорий предлагает выбрать', (tester) async {
    _serve(const []);
    await _open(tester);
    expect(find.text('Выбрать категории'), findsOneWidget);
  });

  testWidgets('без сети можно повторить', (tester) async {
    NotificationsFeed.loader = () async => throw Exception('offline');
    await _open(tester);
    _serve([_listing('a', const Duration(minutes: 5))]);
    await tester.tap(find.text('Повторить'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Квартира a'), findsOneWidget);
  });

  testWidgets('точка на колокольчике', (tester) async {
    void noop() {}
    for (final dot in [false, true]) {
      await tester.pumpWidget(_app(Scaffold(
        bottomNavigationBar: EkbBottomNavBar(
          currentIndex: 0,
          onHomeTap: noop,
          onNotificationsTap: noop,
          onCreateTap: noop,
          onListingsTap: noop,
          onProfileTap: noop,
          homeLabel: 'Главная',
          notificationsLabel: 'Уведомления',
          createLabel: 'Объявление',
          listingsLabel: 'Нравится',
          profileLabel: 'Профиль',
          notificationsDot: dot,
        ),
      )));
      await tester.pump();
      expect(find.byKey(NavDot.dotKey), dot ? findsOneWidget : findsNothing);
    }
  });
}
