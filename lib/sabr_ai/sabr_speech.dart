import 'sabr_query.dart';
import 'sabr_results.dart';

/// Строка «что я понял» под ответом: «Район: центр», «Тип: неясен».
class SabrSlot {
  const SabrSlot(this.label, this.value, {this.missing = false});

  final String label;
  final String value;

  /// Человек этого не сказал — показываем пунктиром.
  final bool missing;
}

/// Кнопка уточняющего вопроса «Что именно ищешь?».
class SabrChoice {
  const SabrChoice(this.type, this.title, this.subtitle);

  final HousingType type;
  final String title;
  final String subtitle;
}

/// Тексты ответов Sabr AI на русском и кыргызском. Жирное — в `**…**`.
///
/// Правила из брифа: сначала показать, что есть, потом один вопрос; то, что
/// человек уже сказал, не переспрашивать.
class SabrSpeech {
  const SabrSpeech({required this.ky});

  /// Кыргызский язык приложения (иначе русский).
  final bool ky;

  String _t(String ru, String kyText) => ky ? kyText : ru;

  static String _digits(int value) => '$value'.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => '\u00A0',
      );

  /// «до 10 000 ₽»
  String upTo(int rubles) => _t(
        'до ${_digits(rubles)}\u00A0₽',
        '${_digits(rubles)}\u00A0₽ чейин',
      );

  String typeName(HousingType type) => switch (type) {
        HousingType.flat => _t('квартира', 'батир'),
        HousingType.room => _t('комната', 'бөлмө'),
        HousingType.bed => _t('койка', 'койка-орун'),
      };

  String get wholeCity => _t('Весь город', 'Бүт шаар');
  String get withHousing => _t('С жильём', 'Турак жайы менен');
  String get noExperience => _t('Без опыта', 'Тажрыйбасыз');
  String get withMeals => _t('С питанием', 'Тамак-ашы менен');
  String get retry => _t('Повторить', 'Кайталоо');
  String get inThisDistrict => _t('В этом районе', 'Ушул районда');
  String get newBadge => _t('Новое', 'Жаңы');
  String showMore(int count) => _t('Показать ещё $count', 'Дагы $count көрсөтүү');

  List<SabrChoice> get choices => [
        SabrChoice(
          HousingType.flat,
          _t('Отдельная квартира', 'Өзүнчө батир'),
          _t('Студия, однушка, двушка…', 'Студия, бир же эки бөлмөлүү…'),
        ),
        SabrChoice(
          HousingType.room,
          _t('Комната', 'Бөлмө'),
          _t('Отдельная комната в квартире', 'Батирдеги өзүнчө бөлмө'),
        ),
        SabrChoice(
          HousingType.bed,
          _t('Койко-место', 'Койка-орун'),
          _t('С другими людьми, дешевле', 'Башкалар менен бирге, арзаныраак'),
        ),
      ];

  /// Пока ждём ответ. Без названия категории: точки рисует экран.
  String thinking(SabrQuery q) {
    if (q.isEmpty) return _t('Секунду', 'Бир секунд');
    return _t('Ищу', 'Издеп жатам');
  }

  String get loadFailed => _t(
        'Не получилось загрузить объявления. Проверьте интернет и попробуйте '
            'ещё раз.',
        'Жарнамаларды жүктөө мүмкүн болгон жок. Интернетти текшерип, кайра '
            'аракет кылыңыз.',
      );

  /// Нет LLM / сервер недоступен — без отката на правила телефона.
  String get unavailable => _t(
        'По техническим причинам Dos Ai сейчас не работает. Мы уже знаем '
            'об этом и постараемся починить.',
        'Техникалык себептерден улам Dos Ai азыр иштебейт. Биз билебиз '
            'жана оңдоого аракет кылабыз.',
      );

  String _districtIsEmpty(SabrDistrict d) => _t(
        'В районе «${d.label(ky: false)}» сейчас пусто — показываю другие '
            'районы.',
        '«${d.label(ky: true)}» районунда азыр жок — башка райондорду '
            'көрсөтүп жатам.',
      );

  List<String> _jobFlags(SabrQuery q) => [
        if (q.jobHousing) withHousing.toLowerCase(),
        if (q.jobNoExperience) noExperience.toLowerCase(),
        if (q.jobMeals) withMeals.toLowerCase(),
      ];

  String _termsPhrase(SabrQuery q) => q.terms.isNotEmpty
      ? q.terms.join(' ')
      : (q.district?.label(ky: ky) ?? '');

  /// Абзацы ответа. Цену 3 месяца не спрашиваем (решение из брифа).
  List<String> reply(SabrQuery q, SabrResults r, {bool hasPresets = false}) {
    final district = q.district;
    final emptyDistrict =
        r.districtEmpty && district != null ? _districtIsEmpty(district) : null;

    switch (q.topic) {
      case SabrTopic.housing:
        if (r.items.isEmpty) {
          return [
            _t('По такому запросу сейчас ничего нет.',
                'Мындай суроо боюнча азыр эч нерсе жок.'),
            _t(
              'Попробуйте другой район или тип — объявления добавляют каждый '
                  'день.',
              'Башка районду же түрүн байкап көрүңүз — жарнамалар күн сайын '
                  'кошулат.',
            ),
          ];
        }
        final type = q.housingType;
        final summary = [
          if (type != null) typeName(type),
          if (district != null) district.label(ky: ky),
        ].join(' · ');

        if (type == null) {
          final first = emptyDistrict ??
              (district == null
                  ? _t('Вот свежее жильё по всему городу.',
                      'Шаар боюнча жаңы турак жайлар.')
                  : _t(
                      'Понял район — **${district.label(ky: false)}**. Вот '
                          'что там есть.',
                      'Район түшүнүктүү — **${district.label(ky: true)}**. '
                          'Ал жерде булар бар.',
                    ));
          return [
            first,
            _t('Что именно ищете — квартиру, комнату или койку?',
                'Эмне издеп жатасыз — батирби, бөлмөбү же койка-орунбу?'),
          ];
        }
        return [
          [
            _t(
              'Понял: **$summary**. Лишних вопросов нет — сразу варианты.',
              'Түшүндүм: **$summary**. Ашыкча суроо жок — дароо варианттар.',
            ),
            if (emptyDistrict != null) emptyDistrict,
          ].join(' '),
        ];

      case SabrTopic.job:
        final flags = _jobFlags(q);
        if (r.items.isEmpty) {
          return [
            _t('Таких вакансий сейчас нет.', 'Мындай жумуш азыр жок.'),
            if (flags.isNotEmpty)
              _t('Снимите условие ниже — покажу остальные.',
                  'Төмөндөн шартты алып салыңыз — калганын көрсөтөм.'),
          ];
        }
        return [
          [
            flags.isEmpty
                ? _t('Вот свежие вакансии.', 'Мына жаңы жумуштар.')
                : _t('Свежие вакансии: **${flags.join(' · ')}**.',
                    'Жаңы жумуштар: **${flags.join(' · ')}**.'),
            if (emptyDistrict != null) emptyDistrict,
          ].join(' '),
          if (flags.length < 3)
            _t(
              'Могу оставить только с жильём, без опыта или с питанием — '
                  'нажмите ниже.',
              'Турак жайы менен, тажрыйбасыз же тамак-ашы менен гана '
                  'калтыра алам — төмөндөн басыңыз.',
            ),
        ];

      case SabrTopic.taxi:
      case SabrTopic.auto:
      case SabrTopic.services:
      case SabrTopic.sell:
      case SabrTopic.other:
        if (q.isEmpty) {
          return [
            _t(
              'Напишите, что ищете: жильё, работу или что-то из объявлений. '
                  'Например: «койка на Уралмаше».',
              'Эмне издеп жатканыңызды жазыңыз: турак жай, жумуш же жарнамалардан '
                  'бир нерсе. Мисалы: «Уралмаштан койка».',
            ),
          ];
        }
        final phrase = _termsPhrase(q);
        if (r.items.isEmpty) {
          return [
            _t(
              'По запросу «$phrase» ничего не нашёл. Попробуйте написать '
                  'по-другому.',
              '«$phrase» боюнча эч нерсе табылган жок. Башкача жазып көрүңүз.',
            ),
          ];
        }
        return [
          _t('Вот что нашёл по запросу «$phrase».',
              '«$phrase» боюнча табылгандар.'),
        ];
    }
  }

  /// Подпись над карточками.
  String found(SabrQuery q, SabrResults r) {
    final n = r.items.length;
    if (n == 0) return '';
    if (r.districtEmpty) {
      return _t('В других районах: $n', 'Башка райондордо: $n');
    }
    if (q.topic == SabrTopic.housing && q.housingType == null) {
      return _t('Всё вперемешку: $n', 'Баары аралаш: $n');
    }
    return _t('Найдено: $n', 'Табылды: $n');
  }

  /// Заголовок и подсказка для блока «пусто» (null — блок не нужен).
  (String title, String hint)? emptyBox(SabrQuery q, SabrResults r) {
    if (q.isEmpty) return null;
    if (r.items.isEmpty) {
      return (
        _t('Под эти условия пока пусто', 'Бул шарттар боюнча азырынча бош'),
        _t('Снимите фильтр или напишите по-другому.',
            'Чыпканы алып салыңыз же башкача жазыңыз.'),
      );
    }
    if (r.districtEmpty) {
      return (
        _t('В этом районе пока нет', 'Бул районда азырынча жок'),
        _t('Ниже — варианты из других районов.',
            'Төмөндө — башка райондордогу варианттар.'),
      );
    }
    return null;
  }

  /// «Что я понял» — [wholeCity]: район снят чипом «Весь город».
  List<SabrSlot> slots(SabrQuery q, {bool wholeCity = false}) {
    final district = q.district;
    final districtLabel = _t('Район', 'Район');
    final notSaid = _t('не указан', 'айтылган эмес');

    switch (q.topic) {
      case SabrTopic.housing:
        final type = q.housingType;
        return [
          if (district != null)
            SabrSlot(districtLabel, district.label(ky: ky))
          else if (wholeCity)
            SabrSlot(districtLabel, this.wholeCity.toLowerCase())
          else
            SabrSlot(districtLabel, notSaid, missing: true),
          if (type != null)
            SabrSlot(_t('Тип', 'Түрү'), typeName(type))
          else
            SabrSlot(_t('Тип', 'Түрү'), _t('неясен', 'белгисиз'),
                missing: true),
        ];
      case SabrTopic.job:
        final flags = _jobFlags(q);
        return [
          SabrSlot(_t('Категория', 'Категория'), _t('работа', 'жумуш')),
          if (flags.isNotEmpty)
            SabrSlot(_t('Условие', 'Шарт'), flags.join(', '))
          else
            SabrSlot(_t('Условие', 'Шарт'), _t('любое', 'баары'),
                missing: true),
          if (district != null) SabrSlot(districtLabel, district.label(ky: ky)),
        ];
      case SabrTopic.taxi:
      case SabrTopic.auto:
      case SabrTopic.services:
      case SabrTopic.sell:
      case SabrTopic.other:
        if (q.isEmpty) return const [];
        final category = switch (q.topic) {
          SabrTopic.taxi => _t('такси / граница', 'такси / чек ара'),
          SabrTopic.auto => _t('авто', 'авто'),
          SabrTopic.services => _t('услуги', 'кызмат'),
          SabrTopic.sell => _t('продажа', 'сатуу'),
          _ => null,
        };
        final phrase = _termsPhrase(q);
        return [
          if (category != null)
            SabrSlot(_t('Категория', 'Категория'), category),
          if (phrase.isNotEmpty)
            SabrSlot(
              _t('Запрос', 'Суроо'),
              phrase.length > 28 ? '${phrase.substring(0, 28)}…' : phrase,
            ),
        ];
    }
  }
}
