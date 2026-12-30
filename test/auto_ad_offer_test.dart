import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/flutter_flow/internationalization.dart';
import 'package:ekbkyrgyzdar/published/published_widget.dart';
import 'package:ekbkyrgyzdar/services/auto_ad_offer.dart';

Widget _app(int? categoryId, {String lang = 'ky'}) => MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('ru'), Locale('ky')],
      localizationsDelegates: const [
        FFLocalizationsDelegate(),
        FallbackMaterialLocalizationDelegate(),
        FallbackCupertinoLocalizationDelegate(),
        DefaultWidgetsLocalizations.delegate,
      ],
      home: PublishedWidget(
          title: 'Toyota Camry, 2018', categoryId: categoryId),
    );

void main() {
  test('offer is only for car sales', () {
    expect([1, 101].every(showsAutoAdOffer), isTrue);
    // Запчасти, аренда, таксопарк, уста, работа, нет категории.
    expect([104, 105, 106, 107, 2, 0, null].any(showsAutoAdOffer), isFalse);
  });

  test('WhatsApp link carries the ready message', () {
    final uri = autoAdWhatsAppUri(' BMW X5 & торг #1 ');
    expect(uri.host, 'wa.me');
    expect(uri.path, '/79964942099');
    expect(uri.queryParameters['text']!.split('\n'), [
      'Ассалому алейкум! EKBKG ден жазып жатам, машина реклама кылыш керек.',
      'Машина: BMW X5 & торг #1',
      'Промокод: AVTO50',
    ]);
    expect(autoAdWhatsAppUri(null).queryParameters['text'],
        isNot(contains('Машина:')));
  });

  for (final lang in ['ru', 'ky']) {
    testWidgets('car sale shows the offer without overflow ($lang)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(_app(101, lang: lang));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text('−50%'), findsOneWidget);
      expect(find.text(lang == 'ru' ? 'Получить скидку' : 'Скидка алуу'),
          findsOneWidget);
    });
  }

  testWidgets('spare parts keep the usual screen', (tester) async {
    await tester.pumpWidget(_app(104));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('−50%'), findsNothing);
    expect(find.text('Жарнама жарыяланды!'), findsOneWidget);
  });
}
