import 'package:ekbkyrgyzdar/flutter_flow/internationalization.dart';
import 'package:ekbkyrgyzdar/notification_settings/notification_settings_widget.dart';
import 'package:ekbkyrgyzdar/services/category_subscriptions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app() => const MaterialApp(
      locale: Locale('ru'),
      supportedLocales: [Locale('ru')],
      localizationsDelegates: [
        FFLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: NotificationSettingsWidget(),
    );

Future<void> _open(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 1200);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 7));
}

void main() {
  testWidgets('выбор сохраняется сразу, без кнопки', (tester) async {
    // 77 — подписка, которой нет в этом списке: её терять нельзя.
    SharedPreferences.setMockInitialValues({
      'category_subscriptions': ['3', '77'],
    });
    await _open(tester);
    expect(find.text('Включено 1 из 8'), findsOneWidget);
    expect(find.text('Готово'), findsNothing);

    // Два быстрых нажатия подряд не затирают друг друга.
    await tester.tap(find.byType(Switch).at(1));
    await tester.tap(find.byType(Switch).at(3));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Включено 3 из 8'), findsOneWidget);
    expect(await CategorySubscriptions.load(), {1, 2, 3, 77});
    expect(tester.takeException(), isNull);
  });

  testWidgets('включить и выключить все', (tester) async {
    SharedPreferences.setMockInitialValues({
      'category_subscriptions': ['77'],
    });
    await _open(tester);
    await tester.tap(find.text('Включить все'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(await CategorySubscriptions.load(),
        {1, 2, 3, 4, 5, 9, 13, 14, 77});

    await tester.tap(find.text('Выключить все'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Включено 0 из 8'), findsOneWidget);
    expect(await CategorySubscriptions.load(), {77});
  });

  testWidgets('без разрешения видна плашка с кнопкой', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _open(tester);
    expect(find.text('Уведомления выключены'), findsOneWidget);
    expect(find.text('Включить'), findsOneWidget);
  });
}
