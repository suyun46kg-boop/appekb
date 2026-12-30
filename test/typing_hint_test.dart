import 'package:ekbkyrgyzdar/components/typing_hint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({bool ticker = true, bool reduceMotion = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: TickerMode(
          enabled: ticker,
          child: const Scaffold(
            body: TypingHint(
              words: ['Дом', 'Авто'],
              fallback: 'Найти',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ),
      ),
    );

String _text(WidgetTester t) => t.widget<Text>(find.byType(Text)).data!;

void main() {
  testWidgets('печатает, стирает и переходит к следующему слову', (t) async {
    await t.pumpWidget(_app());
    expect(_text(t), '');
    await t.pump(TypingHint.holdEmpty);
    expect(_text(t), 'Д');
    await t.pump(TypingHint.typeStep);
    await t.pump(TypingHint.typeStep);
    expect(_text(t), 'Дом');
    await t.pump(TypingHint.holdFull);
    expect(_text(t), 'До');
    await t.pump(TypingHint.eraseStep);
    await t.pump(TypingHint.eraseStep);
    expect(_text(t), '');
    await t.pump(TypingHint.holdEmpty);
    expect(_text(t), 'А');
  });

  testWidgets('на скрытой вкладке стоит на паузе и потом продолжает',
      (t) async {
    await t.pumpWidget(_app());
    await t.pump(TypingHint.holdEmpty);
    await t.pumpWidget(_app(ticker: false));
    await t.pump(const Duration(seconds: 5));
    expect(_text(t), 'Д');
    await t.pumpWidget(_app());
    await t.pump(TypingHint.holdEmpty);
    expect(_text(t), 'До');
  });

  testWidgets('после круга минуту стоит обычная подсказка', (t) async {
    await t.pumpWidget(_app());
    // Круг «Дом» → «Авто» идёт, пока не вернётся обычная подсказка.
    var steps = 0;
    while (_text(t) != 'Найти' && steps++ < 200) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(_text(t), 'Найти');

    // Уход на другую вкладку и обратно паузу не сокращает.
    await t.pump(const Duration(seconds: 20));
    await t.pumpWidget(_app(ticker: false));
    await t.pumpWidget(_app());
    await t.pump(const Duration(seconds: 39));
    expect(_text(t), 'Найти');

    await t.pump(const Duration(seconds: 1));
    await t.pump(TypingHint.holdEmpty);
    expect(_text(t), 'Д');
  });

  testWidgets('без анимаций показывает обычную подсказку', (t) async {
    await t.pumpWidget(_app(reduceMotion: true));
    await t.pump(const Duration(seconds: 5));
    expect(_text(t), 'Найти');
  });
}
