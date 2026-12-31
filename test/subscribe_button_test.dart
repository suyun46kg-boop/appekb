import 'package:ekbkyrgyzdar/components/subscribe_button.dart';
import 'package:ekbkyrgyzdar/flutter_flow/internationalization.dart';
import 'package:ekbkyrgyzdar/services/category_subscriptions.dart';
import 'package:ekbkyrgyzdar/tovarypocategoy/tovarypocategoy_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('кнопка на странице категории подписывает и отписывает',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'category_subscriptions': ['1'],
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale('ru'),
      supportedLocales: [Locale('ru')],
      localizationsDelegates: [
        FFLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: TovarypocategoyWidget(paramcatid: 3),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.notifications_none_rounded), findsNothing);
    await tester.tap(find.text('Подписаться'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Вы подписаны'), findsOneWidget);
    expect(await CategorySubscriptions.load(), {1, 3});

    await tester.tap(find.byType(SubscribeButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Подписаться'), findsOneWidget);
    expect(await CategorySubscriptions.load(), {1});
    // SHOT
    await tester.pump(const Duration(seconds: 7));
  });
}
