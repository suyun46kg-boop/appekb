import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/backend/supabase/database/tables/listings.dart';
import 'package:ekbkyrgyzdar/components/dos_face.dart';
import 'package:ekbkyrgyzdar/flutter_flow/internationalization.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_ai_parts.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_ai_widget.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_engine.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_query.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_results.dart';
import 'package:ekbkyrgyzdar/sabr_ai/sabr_speech.dart';

SabrItem _item(
  String id,
  String title, {
  String description = '',
  num? price,
  int category = 301,
  String? city,
}) =>
    SabrItem(ListingsRow({
      'id': id,
      'title': title,
      'description': description,
      'price': price,
      'category_id': category,
      'city': city,
      'created_at': '2026-12-01T10:00:00Z',
    }));

final _housing = [
  _item('bed-ural', 'Койко-место на Уралмаше', price: 7000),
  _item('bed-ural-2', 'Сдаю койку, Уралмаш', price: 12000),
  _item('room-ural', 'Комната на Уралмаше', price: 14000),
  _item('room-center', 'Сдаётся комната в центре', price: 16000),
  _item('flat-center', 'Однушка в центре', price: 35000),
  _item('flat-elmash', 'Квартира на Эльмаше, 2 комнаты', price: 30000),
  _item('flat-noprice', 'Студия, Ботаника'),
  _item('wanted', 'Ищу комнату на Уралмаше', price: 9000, category: 302),
];

final _jobs = [
  _item('job-1', 'Требуется грузчик', description: 'жильё предоставляем, питание', category: 201),
  _item('job-2', 'Нужен повар', description: 'опыт от года', category: 201),
  _item('job-3', 'Разнорабочий', description: 'без опыта, обучение', category: 5),
  _item('resume', 'Ищу работу водителем', description: 'без опыта', category: 202),
];

List<String> _ids(SabrResults r) => [for (final item in r.items) item.id];

void main() {
  group('budget', () {
    test('thousands, plain numbers, ranges, kyrgyz', () {
      expect(parseSabrBudget('койка до 10 тысяч'), 10000);
      expect(parseSabrBudget('до 15к'), 15000);
      expect(parseSabrBudget('до 12 000 ₽'), 12000);
      expect(parseSabrBudget('12.000 рублей'), 12000);
      expect(parseSabrBudget('7.5 тысяч'), 7500);
      expect(parseSabrBudget('10-15 тысяч'), 15000);
      expect(parseSabrBudget('20 тыс. в месяц'), 20000);
      expect(parseSabrBudget('10 миңге чейин'), 10000);
      expect(parseSabrBudget('бюджет 25000'), 25000);
    });

    test('room counts, areas and years are not money', () {
      expect(parseSabrBudget('2-комнатная квартира'), isNull);
      expect(parseSabrBudget('2к квартира'), isNull);
      expect(parseSabrBudget('студия 25 м²'), isNull);
      expect(parseSabrBudget('в 2026 году'), isNull);
      expect(parseSabrBudget('нужна квартира'), isNull);
    });
  });

  group('districts', () {
    test('found in any case and form', () {
      expect(findSabrDistrict('койка на Уралмаше')?.id, 'uralmash');
      expect(findSabrDistrict('квартира в центре')?.id, 'center');
      expect(findSabrDistrict('шаардын борборунда батир')?.id, 'center');
      expect(findSabrDistrict('однушка на Химмаше')?.id, 'himmash');
      expect(findSabrDistrict('комната на ВИЗе')?.id, 'viz');
      expect(findSabrDistrict('рядом с автовокзалом')?.id, 'avtovokzal');
      expect(findSabrDistrict('у вокзала')?.id, 'vokzal');
      expect(findSabrDistrict('в Академе')?.id, 'akadem');
    });

    test('lookalikes are not districts', () {
      expect(findSabrDistrict('работа в торговом центре'), isNull);
      expect(findSabrDistrict('миграционный центр'), isNull);
      expect(findSabrDistrict('нужна виза'), isNull);
      expect(findSabrDistrict('центральный рынок'), isNull);
      expect(findSabrDistrict('нужна квартира'), isNull);
    });
  });

  group('housing type', () {
    test('query: «квартира» alone is unclear', () {
      expect(housingTypeInQuery('нужна квартира в центре'), isNull);
      expect(housingTypeInQuery('батир керек'), isNull);
      expect(housingTypeInQuery('жильё до 5к'), isNull);
    });

    test('query: explicit types', () {
      expect(housingTypeInQuery('нужна однушка'), HousingType.flat);
      expect(housingTypeInQuery('студия у метро'), HousingType.flat);
      expect(housingTypeInQuery('2-комнатная квартира'), HousingType.flat);
      expect(housingTypeInQuery('1 бөлмөлүү батир'), HousingType.flat);
      expect(housingTypeInQuery('комната'), HousingType.room);
      expect(housingTypeInQuery('бөлмө керек'), HousingType.room);
      expect(housingTypeInQuery('койко-место'), HousingType.bed);
      expect(housingTypeInQuery('нужна койка'), HousingType.bed);
    });

    test('listing: title wins over description', () {
      expect(classifyHousing('Сдаётся квартира', 'две комнаты, мебель'),
          HousingType.flat);
      expect(classifyHousing('Сдаётся комната в 3-комнатной квартире', ''),
          HousingType.room);
      expect(classifyHousing('Сдам 2 комнаты', ''), HousingType.flat);
      expect(classifyHousing('Койка, хостел', ''), HousingType.bed);
      expect(classifyHousing('Квартира, сдаю койко-место', ''),
          HousingType.bed);
      expect(classifyHousing('Жильё для земляков', 'есть комната, 12 000'),
          HousingType.room);
      expect(classifyHousing('Сдаю', ''), isNull);
    });
  });

  group('parseSabrQuery', () {
    test('«квартира в центре»: housing, district known, type asked later', () {
      final q = parseSabrQuery('Нужна квартира в центре');
      expect(q.topic, SabrTopic.housing);
      expect(q.district?.id, 'center');
      expect(q.housingType, isNull);
      expect(q.maxPrice, isNull);
    });

    test('everything said at once — nothing left to ask', () {
      final q = parseSabrQuery('Нужна койка на Уралмаше до 10 тысяч');
      expect(q.topic, SabrTopic.housing);
      expect(q.housingType, HousingType.bed);
      expect(q.district?.id, 'uralmash');
      expect(q.maxPrice, 10000);
    });

    test('kyrgyz', () {
      final q = parseSabrQuery('Бөлмө керек 12 миңге чейин');
      expect(q.topic, SabrTopic.housing);
      expect(q.housingType, HousingType.room);
      expect(q.maxPrice, 12000);

      expect(parseSabrQuery('Жумуш керек').topic, SabrTopic.job);
      expect(parseSabrQuery('батир издеп жатам').topic, SabrTopic.housing);
      expect(parseSabrQuery('квартира керек').offerOrSeek, 'offer');
      expect(parseSabrQuery('сдаю квартиру').offerOrSeek, 'seek');
    });

    test('job with housing is a job, flat near work is housing', () {
      final job = parseSabrQuery('Работа с проживанием без опыта');
      expect(job.topic, SabrTopic.job);
      expect(job.jobHousing, isTrue);
      expect(job.jobNoExperience, isTrue);
      expect(job.maxPrice, isNull);

      final home = parseSabrQuery('Квартира рядом с работой');
      expect(home.topic, SabrTopic.housing);
      expect(home.jobHousing, isFalse);
    });

    test('other: leftover words become search terms', () {
      final q = parseSabrQuery('Ищу велосипед до 5000');
      expect(q.topic, SabrTopic.other);
      expect(q.terms, ['велосипед']);
      expect(q.maxPrice, 5000);

      expect(parseSabrQuery('Привет').isEmpty, isTrue);
      expect(parseSabrQuery('Как оформить патент?').terms,
          ['оформить', 'патент']);
    });

    test('short follow-ups refine the previous query', () {
      final first = parseSabrQuery('Нужна квартира в центре');

      final room = parseSabrQuery('Комната', previous: first);
      expect(room.refinement, isTrue);
      expect(room.housingType, HousingType.room);
      expect(room.district?.id, 'center');

      final cheap = parseSabrQuery('до 15 тысяч', previous: room);
      expect(cheap.refinement, isTrue);
      expect(cheap.housingType, HousingType.room);
      expect(cheap.district?.id, 'center');
      expect(cheap.maxPrice, 15000);

      final moved = parseSabrQuery('а на Эльмаше?', previous: cheap);
      expect(moved.district?.id, 'elmash');
      expect(moved.maxPrice, 15000);
    });

    test('a new full request starts over', () {
      final first = parseSabrQuery('Нужна койка на Уралмаше до 8 тысяч');
      final next = parseSabrQuery('Нужна квартира на Химмаше', previous: first);
      expect(next.refinement, isFalse);
      expect(next.housingType, isNull);
      expect(next.maxPrice, isNull);
      expect(next.district?.id, 'himmash');

      final job = parseSabrQuery('ищу работу', previous: first);
      expect(job.topic, SabrTopic.job);
      expect(job.district, isNull);
    });
  });

  group('sabrFilter', () {
    test('type and district narrow the list', () {
      final all = sabrFilter(_housing, parseSabrQuery('нужно жильё'));
      // «Ищу комнату» (категория «квартира нужна») — не предложение.
      expect(_ids(all), isNot(contains('wanted')));
      expect(all.items, hasLength(7));

      // Цену 3 месяца не фильтруем — остаются обе койки на Уралмаше.
      final beds = sabrFilter(
          _housing, parseSabrQuery('Нужна койка на Уралмаше до 10 тысяч'));
      expect(_ids(beds), ['bed-ural', 'bed-ural-2']);
      expect(beds.districtEmpty, isFalse);

      final rooms = sabrFilter(_housing, parseSabrQuery('комната'));
      expect(_ids(rooms), ['room-ural', 'room-center']);
    });

    test('listings without a price still appear', () {
      final any = sabrFilter(_housing, parseSabrQuery('нужна студия'));
      expect(_ids(any), contains('flat-noprice'));
      expect(_ids(any), contains('flat-center'));
    });

    test('empty district falls back to the rest of the city', () {
      final r = sabrFilter(_housing, parseSabrQuery('Однушка на Химмаше'));
      expect(r.districtEmpty, isTrue);
      expect(_ids(r), ['flat-center', 'flat-elmash', 'flat-noprice']);
    });

    test('jobs: resumes are hidden, conditions filter', () {
      final all = sabrFilter(_jobs, parseSabrQuery('ищу работу'));
      expect(_ids(all), ['job-1', 'job-2', 'job-3']);

      final withHome = sabrFilter(_jobs, parseSabrQuery('Работа с жильём'));
      expect(_ids(withHome), ['job-1']);

      final ky = parseSabrQuery('Турак жайы менен жумуш');
      expect(ky.topic, SabrTopic.job);
      expect(ky.jobHousing, isTrue);

      final noExp = sabrFilter(_jobs, parseSabrQuery('работа без опыта'));
      expect(_ids(noExp), ['job-3']);
    });

    test('budget presets still compute from prices (chips off in UI)', () {
      final q = parseSabrQuery('нужно жильё');
      expect(sabrBudgetPresets(_housing, q), isNotEmpty);
      expect(sabrBudgetPresets(_housing.take(3).toList(), q), isEmpty);
    });
  });

  group('speech', () {
    const ru = SabrSpeech(ky: false);
    const ky = SabrSpeech(ky: true);

    test('asks only what was not said', () {
      final vague = parseSabrQuery('Нужна квартира в центре');
      final vagueReply = ru
          .reply(vague, sabrFilter(_housing, vague), hasPresets: true)
          .join(' ');
      expect(vagueReply, contains('**центр**'));
      expect(vagueReply, contains('квартиру, комнату или койку'));
      expect(vagueReply, isNot(contains('суммы')));

      final full = parseSabrQuery('Нужна койка на Уралмаше до 10 тысяч');
      final fullReply =
          ru.reply(full, sabrFilter(_housing, full), hasPresets: true);
      expect(fullReply, hasLength(1));
      expect(fullReply.single, contains('койка · Уралмаш'));
      expect(fullReply.single, isNot(contains('?')));
    });

    test('empty district and empty message are said plainly', () {
      final q = parseSabrQuery('Однушка на Химмаше до 40 тысяч');
      final r = sabrFilter(_housing, q);
      expect(ru.reply(q, r, hasPresets: false).single, contains('«Химмаш»'));
      expect(ru.found(q, r), 'В других районах: 3');
      expect(ru.emptyBox(q, r)?.$1, 'В этом районе пока нет');

      final hello = parseSabrQuery('Привет');
      expect(ru.reply(hello, sabrFilter(const [], hello), hasPresets: false)
          .single, contains('Напишите, что ищете'));
      expect(ru.slots(hello), isEmpty);
    });

    test('type question moves out of the reply', () {
      const cut = SabrSpeech.withoutTypeQuestion;
      expect(cut(['Вот **центр**.', 'Квартиру или комнату?']),
          ['Вот **центр**.']);
      expect(cut(['Нашёл два варианта. Вам комнату или койку?']),
          ['Нашёл два варианта.']);
      // Другой вопрос, нет вопроса, только вопрос — текст не трогаем.
      expect(cut(['Вот что есть.', 'На какой срок?']), isNull);
      expect(cut(['Вот комнаты.']), isNull);
      expect(cut(['Квартиру или комнату?']), isNull);
      expect(cut(const []), isNull);
    });

    test('slots show what is known and what is missing', () {
      final slots = ru.slots(parseSabrQuery('Нужна квартира в центре'));
      expect([
        for (final s in slots) '${s.label}:${s.value}:${s.missing}',
      ], [
        'Район:центр:false',
        'Тип:неясен:true',
      ]);
      final kySlots = ky.slots(parseSabrQuery('Борбордон бөлмө керек'));
      expect(kySlots.first.value, 'борбор');
      expect(kySlots[1].value, 'бөлмө');
    });
  });

  test('search stems tolerate word endings', () {
    expect(sabrSearchStem('велосипеды'), 'велосипе');
    expect(sabrSearchStem('машину'), 'машин');
    expect(sabrSearchStem('диван'), 'дива');
    expect(sabrSearchStem('кот'), 'кот');
  });

  group('screen', () {
    Widget app(SabrPoolLoader loader) => MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('ky')],
          localizationsDelegates: const [
            FFLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SabrAiWidget(loadPool: loader),
        );

    testWidgets('greeting → question → cards → follow-up question',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final asked = <SabrQuery>[];
      await tester.pumpWidget(app((q) async {
        asked.add(q);
        return _housing;
      }));

      expect(find.textContaining('Салам, друг'), findsOneWidget);
      expect(find.text('Dos Ai'), findsOneWidget);
      expect(find.byType(DosFace), findsWidgets);
      expect(find.text('Нужна квартира'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Нужна квартира в центре');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(find.text('Нужна квартира в центре'), findsOneWidget);
      expect(find.textContaining('Ищу'), findsOneWidget);
      expect(find.textContaining('жильё'), findsNothing);

      // Загрузка + «печать» ответа.
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));

      expect(asked.single.district?.id, 'center');
      // Тип жилья ещё не назван — комнаты и квартиры вместе.
      expect(find.text('Найдено: 2'), findsOneWidget);
      expect(find.text('Сдаётся комната в центре'), findsOneWidget);
      expect(find.text('Однушка в центре'), findsOneWidget);
      expect(find.text('Койко-место на Уралмаше'), findsNothing);
      expect(find.widgetWithText(SabrChip, 'Квартира'), findsOneWidget);
      expect(find.widgetWithText(SabrChip, 'Койка'), findsOneWidget);
      // Вопрос стоит один раз — над кнопками.
      expect(find.text('Что именно ищете?'), findsOneWidget);
      expect(find.textContaining('комнату или койку'), findsNothing);

      // Ответ на уточняющий вопрос — новый шаг диалога.
      // «Комната» есть и меткой на фото карточки — жмём именно кнопку.
      final roomChoice = find.widgetWithText(SabrChip, 'Комната');
      await tester.ensureVisible(roomChoice);
      await tester.pump();
      await tester.tap(roomChoice);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));

      expect(asked.last.housingType, HousingType.room);
      expect(asked.last.district?.id, 'center');
      expect(find.text('Найдено: 1'), findsOneWidget);
      // На первый вопрос уже ответили — кнопки выбора остались только у
      // последнего ответа, а тип там известен.
      expect(find.text('Что именно ищете?'), findsNothing);
      expect(find.widgetWithText(SabrChip, 'Квартира'), findsNothing);
    });

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('example starts a search', (tester) async {
      final asked = <SabrQuery>[];
      await tester.pumpWidget(app((q) async {
        asked.add(q);
        return _housing;
      }));
      for (final example in ['Квартира', 'Работа', 'Авто', 'Услуги']) {
        expect(find.widgetWithText(SabrChip, example), findsOneWidget);
      }
      await tester.tap(find.widgetWithText(SabrChip, 'Работа'));
      await settle(tester);
      expect(asked.single.topic, SabrTopic.job);
    });

    testWidgets('whole city searches again',
        (tester) async {
      final asked = <SabrQuery>[];
      await tester.pumpWidget(app((q) async {
        asked.add(q);
        return _housing;
      }));
      await tester.enterText(find.byType(TextField), 'Койка на Уралмаше');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(asked.single.district?.id, 'uralmash');

      await tester.ensureVisible(find.text('Весь город'));
      await tester.pump();
      await tester.tap(find.text('Весь город'));
      await settle(tester);
      expect(asked, hasLength(2));
      expect(asked.last.district, isNull);
      expect(asked.last.housingType, HousingType.bed);
    });

    testWidgets('slow answer can be cancelled, late reply is dropped',
        (tester) async {
      final reply = Completer<List<SabrItem>>();
      await tester.pumpWidget(app((q) => reply.future));
      await tester.enterText(find.byType(TextField), 'Нужна комната');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(find.text('Отменить'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Ещё немного'), findsOneWidget);

      await tester.tap(find.text('Отменить'));
      await tester.pump();
      expect(find.text('Нужна комната'), findsOneWidget); // снова в поле
      reply.complete(_housing);
      await settle(tester);
      expect(find.byType(SabrListingCard), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('filter keeps the order of the pool', () {
      final cheap = [_housing[1], _housing[0]];
      expect(_ids(sabrFilter(cheap, parseSabrQuery('койка'))),
          ['bed-ural-2', 'bed-ural']);
    });

    testWidgets('load error offers a retry', (tester) async {
      var calls = 0;
      await tester.pumpWidget(app((q) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return _jobs;
      }));

      await tester.enterText(find.byType(TextField), 'Ищу работу');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Не получилось загрузить'), findsOneWidget);
      expect(find.text('Обычный поиск'), findsOneWidget);

      await tester.tap(find.text('Повторить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 2);
      expect(find.text('Найдено: 3'), findsOneWidget);
      expect(find.text('С жильём'), findsOneWidget);

      // Чип фильтрует на месте, без нового запроса.
      await tester.ensureVisible(find.text('С жильём'));
      await tester.pump();
      await tester.tap(find.text('С жильём'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 2);
      expect(find.text('Найдено: 1'), findsOneWidget);
    });
  });
}
