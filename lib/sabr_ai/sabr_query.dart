/// Понимание запроса для вкладки Sabr AI.
///
/// Работает на телефоне, без сети и без нейросети: по словам в сообщении
/// определяет, что ищут (жильё / работа / другое), тип жилья, район и сумму.
/// Правила — из брифа владельца (design/ai-assistant):
///   * «квартира» — это «нужно жильё», тип ещё неясен → один вопрос;
///   * то, что человек уже сказал, повторно не спрашиваем;
///   * языки — русский и кыргызский.
///
/// Файл без зависимостей от Flutter — покрыт тестами (test/sabr_ai_test.dart).
library;

enum SabrTopic { housing, job, taxi, auto, services, sell, other }

enum HousingType { flat, room, bed }

/// Буква (латиница, кириллица, кыргызские ө ү ң). `\w` в Dart кириллицу
/// не понимает, поэтому границы слов задаём сами.
const _letter = 'a-zа-яөүң';
const _b = '(?<![$_letter])'; // начало слова
const _e = '(?![$_letter])'; // конец слова

RegExp _re(String pattern) => RegExp(pattern, unicode: true);

/// Нижний регистр, «ё» → «е», одинарные пробелы.
String sabrNormalize(String text) => text
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

// ---------------------------------------------------------------------------
// Районы Екатеринбурга
// ---------------------------------------------------------------------------

class SabrDistrict {
  SabrDistrict(this.id, this.ru, this.stem, String pattern, {String? ky})
      : ky = ky ?? ru,
        _regex = _re(pattern);

  final String id;

  /// Как показываем район человеку.
  final String ru;
  final String ky;

  /// Кусок слова для поиска на сервере (`ilike '%stem%'`); точную проверку
  /// потом делает [mentionedIn].
  final String stem;
  final RegExp _regex;

  String label({required bool ky}) => ky ? this.ky : ru;

  /// Упоминается ли район в тексте ([text] — после [sabrNormalize]).
  bool mentionedIn(String text) {
    if (id != 'center') return _regex.hasMatch(text);
    // «Центр» — ещё и «торговый центр», «миграционный центр»: это не район.
    for (final m in _regex.allMatches(text)) {
      final before = text.substring(0, m.start).trimRight();
      final prev = _lastWord.firstMatch(before)?.group(0) ?? '';
      if (!_notDistrictCenter.hasMatch(prev)) return true;
    }
    return false;
  }

  @override
  String toString() => 'SabrDistrict($id)';
}

final _lastWord = _re('[$_letter]+\$');
final _notDistrictCenter = _re(
  '^(торгов|бизнес|миграц|сервис|учебн|медицин|фитнес|колл|call|детск|'
  'развлекат|паспортн|визов|логистич|распределит|спортивн|культурн|'
  'деловой|делового|деловом|офисн|тц|трц|бц)',
);

final List<SabrDistrict> kSabrDistricts = [
  SabrDistrict('center', 'центр', 'центр', '$_b(центр[а-я]{0,2}|борбор[$_letter]*)$_e',
      ky: 'борбор'),
  SabrDistrict('uralmash', 'Уралмаш', 'уралмаш', '$_bуралмаш'),
  SabrDistrict('elmash', 'Эльмаш', 'эльмаш', '$_bэль?маш'),
  SabrDistrict('himmash', 'Химмаш', 'химмаш', '$_bхиммаш'),
  SabrDistrict('vtorchermet', 'Вторчермет', 'вторч', '$_b(вторчермет|вторчик)'),
  SabrDistrict('vtuzgorodok', 'Втузгородок', 'втуз', '$_b(втузгород|втуз$_e)'),
  SabrDistrict('zhbi', 'ЖБИ', 'жби', '$_bжби$_e'),
  SabrDistrict('botanika', 'Ботаника', 'ботани', '$_bботани(к|ческ)'),
  SabrDistrict('akadem', 'Академический', 'академ', '$_bакадем([еау]|ическ[а-я]*)?$_e'),
  SabrDistrict('shirokaya', 'Широкая Речка', 'речк', '$_bширок[а-я]+ речк'),
  SabrDistrict('pionerka', 'Пионерский', 'пионер', '$_bпионер(ск|к[аеиу]$_e)'),
  SabrDistrict('sortirovka', 'Сортировка', 'сортиров', '$_bсортиров(к|очн)'),
  SabrDistrict('avtovokzal', 'Автовокзал', 'автовокзал', '$_bавтовокзал'),
  SabrDistrict('vokzal', 'Вокзал', 'вокзал', '$_bвокзал'),
  SabrDistrict('viz', 'ВИЗ', 'виз', '$_bвиз(е|овск[а-я]*)?$_e'),
  SabrDistrict('yugo-zapad', 'Юго-Запад', 'запад', '$_bюго[- ]?запад'),
  SabrDistrict('uktus', 'Уктус', 'уктус', '$_bуктус'),
  SabrDistrict('elizavet', 'Елизавет', 'елизавет', '$_bелизавет'),
  SabrDistrict('kompressorny', 'Компрессорный', 'компрессорн', '$_bкомпрессорн'),
  SabrDistrict('shartash', 'Шарташ', 'шарташ', '$_bшарташ'),
  SabrDistrict('sinie-kamni', 'Синие Камни', 'камн', '$_bсин(ие|их) камн'),
  SabrDistrict('parkovy', 'Парковый', 'парков', '$_bпарков(ый|ого|ом)$_e'),
  SabrDistrict('zarechny', 'Заречный', 'заречн', '$_bзаречн'),
  SabrDistrict('koltsovo', 'Кольцово', 'кольцов', '$_bкольцов'),
  SabrDistrict('nizhneisetsk', 'Нижнеисетский', 'исетск', '$_bнижне[- ]?исетск'),
  SabrDistrict('7-klyuchey', 'Семь Ключей', 'ключ', '$_b(семь|7|семи) ключ'),
  SabrDistrict('solnechny', 'Солнечный', 'солнечн', '$_bсолнечн(ый|ого|ом)$_e'),
  SabrDistrict('taganka', 'Таганский ряд', 'таган', '$_bтаган(ск|к[аеиу]$_e)'),
  SabrDistrict('pyshma', 'Верхняя Пышма', 'пышм', '$_bпышм'),
  SabrDistrict('berezovsky', 'Берёзовский', 'зовск', '$_bберезовск'),
  SabrDistrict('verh-isetsky', 'Верх-Исетский', 'исетск', '$_bверх[- ]?исетск'),
  SabrDistrict('chkalovsky', 'Чкаловский', 'чкаловск', '$_bчкаловск'),
  SabrDistrict('ordzhonikidzevsky', 'Орджоникидзевский', 'орджоникидз', '$_bорджоникидз'),
  SabrDistrict('kirovsky', 'Кировский', 'кировск', '$_bкировск(ий|ого|ом)$_e'),
  SabrDistrict('leninsky', 'Ленинский', 'ленинск', '$_bленинск(ий|ого|ом)$_e'),
  SabrDistrict('oktyabrsky', 'Октябрьский', 'октябрьск', '$_bоктябрьск(ий|ого|ом)$_e'),
  SabrDistrict('zheleznodorozhny', 'Железнодорожный', 'железнодорожн',
      '$_bжелезнодорожн(ый|ого|ом)$_e'),
];

/// Район, названный в тексте (первый по списку), или null.
SabrDistrict? findSabrDistrict(String text) {
  final t = sabrNormalize(text);
  for (final d in kSabrDistricts) {
    if (d.mentionedIn(t)) return d;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Тип жилья
// ---------------------------------------------------------------------------

/// «2 комнаты», «3-х комнатная» — это квартира, а не комната.
final _multiRoom = _re('[2-9] ?-? ?х? ?комнат[аы]?$_e');

final _bedRe = _re('$_b(койк|спальн[а-я]+ мест|хостел|орун$_e)');
final _roomRe = _re('$_b(комнат(?!н)|бөлм[өо](?!л))');
final _flatExactRe = _re(
  '$_b(студи|однушк|двушк|трешк|евродвушк|однокомн|двухкомн|трехкомн|'
  '(?<!\\d)[1-5] ?-? ?х? ?(к|ком|комн|комнатн[а-я]*)$_e|'
  'отдельн[а-я]+ (квартир|батир)|(квартир[а-я]*|батир[а-я]*) целиком|'
  'бөлмөлүү)',
);
final _flatLooseRe = _re('$_b(квартир|батир|апартамент)');

/// Слова «про жильё вообще» — тип по ним не понять.
final _housingRe = _re(
  '$_b(квартир|жиль[еяюё]|жилище|аренд|снять|сниму|сдает|сда[юм]$_e|'
  'батир|ижара|турак|үй$_e|үйд|общежит|жатакана)',
);

final _jobRe = _re(
  '$_b(работ|ваканси|подработ|вахт|жумуш|иш$_e|ишке|иши$_e|зарплат|айлык)',
);

/// Тип жилья, названный в запросе. «Квартира» без уточнений — null.
HousingType? housingTypeInQuery(String text) {
  final t = sabrNormalize(text);
  final budget = _budgetMatch(t);
  // Сумму убираем до разбора типа: «до 5к» — не «5-комнатная».
  return _housingType(
    budget == null ? t : t.replaceRange(budget.$2.start, budget.$2.end, ' '),
    looseFlat: false,
  );
}

/// Тип жилья по тексту объявления: сначала заголовок, потом описание.
HousingType? classifyHousing(String? title, String? description) {
  final t = sabrNormalize(title ?? '');
  final byTitle = _housingType(t, looseFlat: true);
  if (byTitle != null) return byTitle;
  final d = sabrNormalize(description ?? '');
  // Длинные описания перечисляют всё подряд («рядом хостел, комнаты…»).
  return _housingType(d.length > 240 ? d.substring(0, 240) : d,
      looseFlat: true);
}

HousingType? _housingType(String text, {required bool looseFlat}) {
  if (text.isEmpty) return null;
  final manyRooms = _multiRoom.hasMatch(text);
  final cleaned = manyRooms ? text.replaceAll(_multiRoom, ' ') : text;
  if (_bedRe.hasMatch(cleaned)) return HousingType.bed;
  if (_roomRe.hasMatch(cleaned)) return HousingType.room;
  if (manyRooms || _flatExactRe.hasMatch(cleaned)) return HousingType.flat;
  if (looseFlat && _flatLooseRe.hasMatch(cleaned)) return HousingType.flat;
  return null;
}

// ---------------------------------------------------------------------------
// Сумма
// ---------------------------------------------------------------------------

final _moneyRe = _re(
  r'(\d{1,3}(?:[ \u00a0.]\d{3})+|\d+(?:[.,]\d)?)'
  '(?: ?[-–] ?(\\d{1,3}(?:[ \\u00a0.]\\d{3})+|\\d+(?:[.,]\\d)?))?'
  ' ?(тысяч[а-я]*|тыс\\.?$_e|т\\.? ?р\\.?$_e|миң[$_letter]*|к$_e|k$_e)?',
);
final _roomsSuffix = RegExp(r'^[кk]$');

/// «до 10 тысяч», «15к», «12 000 ₽», «10 миңге чейин» → рубли. Диапазон
/// «10–15 тысяч» → верхняя граница. Числа вроде «2-комнатная» или «25 м²»
/// суммой не считаются.
int? parseSabrBudget(String text) => _budgetMatch(sabrNormalize(text))?.$1;

(int, RegExpMatch)? _budgetMatch(String t) {
  for (final m in _moneyRe.allMatches(t)) {
    final thousands = m.group(3) != null;
    final raw = m.group(2) ?? m.group(1)!;
    final value = _number(raw, thousands: thousands);
    if (value == null) continue;
    // «2к квартира» — это комнаты; «15к» — уже деньги.
    if (thousands && _roomsSuffix.hasMatch(m.group(3)!) && value < 5) continue;
    final rubles = thousands ? (value * 1000).round() : value.round();
    // Без слова «тысяч» суммой считаем только похожее на аренду/цену.
    if (rubles < (thousands ? 1000 : 3000) || rubles > 3000000) continue;
    return (rubles, m);
  }
  return null;
}

double? _number(String raw, {required bool thousands}) {
  final compact = raw.replaceAll(RegExp(r'[ \u00a0]'), '');
  // «12.000» — разделитель тысяч, «7.5 тысяч» — дробь.
  final grouped = RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(compact);
  final normalized =
      grouped ? compact.replaceAll('.', '') : compact.replaceAll(',', '.');
  final value = double.tryParse(normalized);
  if (value == null) return null;
  if (!thousands && normalized.contains('.')) return null;
  return value;
}

// ---------------------------------------------------------------------------
// Условия работы
// ---------------------------------------------------------------------------

final _jobHousingRe = _re(
  '(с жиль|жильем|жилье (есть|предостав|бар)|прожив|общежит|жатакана|'
  'жатак|турак жай)',
);
final _jobNoExpRe = _re(
  '(без опыта|опыт не (нужен|требуется|обязателен)|тажрыйбасыз|'
  'тажрыйба (талап|керек) эмес|обучени|обучаем|үйрөт)',
);
final _jobMealsRe = _re('(питани|обед|кормят|тамак)');

bool mentionsJobHousing(String normalized) =>
    _jobHousingRe.hasMatch(normalized);
bool mentionsNoExperience(String normalized) =>
    _jobNoExpRe.hasMatch(normalized);
bool mentionsMeals(String normalized) => _jobMealsRe.hasMatch(normalized);

// ---------------------------------------------------------------------------
// Запрос
// ---------------------------------------------------------------------------

class SabrQuery {
  const SabrQuery({
    required this.topic,
    this.housingType,
    this.district,
    this.maxPrice,
    this.jobHousing = false,
    this.jobNoExperience = false,
    this.jobMeals = false,
    this.terms = const [],
    this.refinement = false,
    this.offerOrSeek,
    this.forWhom,
  });

  final SabrTopic topic;
  final HousingType? housingType;
  final SabrDistrict? district;

  /// Верхняя граница цены, рубли.
  final int? maxPrice;

  final bool jobHousing;
  final bool jobNoExperience;
  final bool jobMeals;

  /// Слова для текстового поиска (то, что не распознано как тип/район/сумма).
  final List<String> terms;

  /// Сообщение уточняло прошлый запрос («до 15 тысяч», «комната»).
  final bool refinement;

  /// `offer` — сдают, `seek` — ищут. Нужно серверу, чтобы не потерять прошлый запрос.
  final String? offerOrSeek;

  /// `male` / `female` / `family` / `any`.
  final String? forWhom;

  /// В сообщении нет ничего, по чему можно искать («привет», «спасибо»).
  bool get isEmpty =>
      topic == SabrTopic.other && terms.isEmpty && district == null;

  SabrQuery copyWith({
    HousingType? Function()? housingType,
    SabrDistrict? Function()? district,
    int? Function()? maxPrice,
    bool? jobHousing,
    bool? jobNoExperience,
    bool? jobMeals,
  }) =>
      SabrQuery(
        topic: topic,
        housingType: housingType != null ? housingType() : this.housingType,
        district: district != null ? district() : this.district,
        maxPrice: maxPrice != null ? maxPrice() : this.maxPrice,
        jobHousing: jobHousing ?? this.jobHousing,
        jobNoExperience: jobNoExperience ?? this.jobNoExperience,
        jobMeals: jobMeals ?? this.jobMeals,
        terms: terms,
        refinement: refinement,
        offerOrSeek: offerOrSeek,
        forWhom: forWhom,
      );
}

/// Слова, которые ничего не говорят о том, что ищут.
const _fillers = <String>{
  'нужна', 'нужен', 'нужно', 'нужны', 'надо', 'ищу', 'ищем', 'ищет', 'хочу',
  'хотим', 'найти', 'найди', 'найдите', 'покажи', 'покажите', 'подскажи',
  'подскажите', 'помоги', 'помогите', 'мне', 'нам', 'меня', 'пожалуйста',
  'плиз', 'есть', 'ли', 'бы', 'или', 'для', 'это', 'как', 'что', 'где',
  'кто', 'там', 'тут', 'еще', 'уже', 'только', 'очень', 'срочно', 'можно',
  'рядом', 'около', 'возле', 'район', 'районе', 'района', 'месяц', 'месяца',
  'рублей', 'руб', 'рубль', 'сом', 'дешевле', 'подешевле', 'недорого',
  'привет', 'здравствуйте', 'салам', 'саламатсызбы', 'добрый', 'день',
  'вечер', 'спасибо', 'рахмат', 'керек', 'издеп', 'жатам', 'жатабыз',
  'бар', 'барбы', 'чейин', 'жакын', 'мага', 'бизге', 'табыш', 'тап',
  'бер', 'берчи', 'арзан', 'арзаныраак', 'айына', 'жана', 'менен', 'жер',
  'жерде', 'долгий', 'срок',
};

final _wordRe = _re('[$_letter]+|\\d+');

/// Разобрать сообщение. [previous] — прошлый запрос в этом чате: короткое
/// уточнение («до 15 тысяч», «комната», «на Эльмаше») дополняет его.
SabrQuery parseSabrQuery(String text, {SabrQuery? previous}) {
  final t = sabrNormalize(text);

  final district = findSabrDistrict(t);
  final budget = _budgetMatch(t);
  // Сумму убираем до разбора типа: «до 5к» — не «5-комнатная».
  final noMoney = budget == null
      ? t
      : t.replaceRange(budget.$2.start, budget.$2.end, ' ');
  final type = _housingType(noMoney, looseFlat: false);

  final jobAt = _firstIndex(t, [_jobRe]);
  // «Работа с жильём», «турак жайы менен жумуш»: жильё здесь — условие
  // работы, а не то, что ищут.
  final housingAt = _firstIndex(
    jobAt < 0 ? t : t.replaceAllMapped(_jobHousingRe, (m) => ' ' * m[0]!.length),
    [_housingRe, _bedRe, _roomRe, _flatExactRe],
  );
  final SabrTopic topic;
  if (jobAt >= 0 && (housingAt < 0 || jobAt < housingAt)) {
    // «Работа с жильём» — работа; «квартира рядом с работой» — жильё.
    topic = SabrTopic.job;
  } else if (housingAt >= 0) {
    topic = SabrTopic.housing;
  } else {
    topic = SabrTopic.other;
  }

  // Всё распознанное вырезаем — остаются слова для текстового поиска.
  var rest = noMoney;
  for (final re in [
    _multiRoom,
    _bedRe,
    _roomRe,
    _flatExactRe,
    _flatLooseRe,
    _housingRe,
    _jobRe,
    _jobHousingRe,
    _jobNoExpRe,
    _jobMealsRe,
    if (district != null) district._regex,
  ]) {
    // Вместе с хвостом слова: «квартир|у», «уралмаш|е».
    rest = rest.replaceAll(_re('${re.pattern}[$_letter]*'), ' ');
  }
  final terms = <String>[
    for (final m in _wordRe.allMatches(rest))
      if (m[0]!.length >= 3 &&
          !_fillers.contains(m[0]) &&
          int.tryParse(m[0]!) == null)
        m[0]!,
  ];

  final query = SabrQuery(
    topic: topic,
    housingType: topic == SabrTopic.housing ? type : null,
    district: district,
    maxPrice: topic == SabrTopic.job ? null : budget?.$1,
    jobHousing: topic == SabrTopic.job && _jobHousingRe.hasMatch(t),
    jobNoExperience: topic == SabrTopic.job && _jobNoExpRe.hasMatch(t),
    jobMeals: topic == SabrTopic.job && _jobMealsRe.hasMatch(t),
    terms: topic == SabrTopic.other ? terms : const [],
    offerOrSeek: _offerOrSeek(t),
    forWhom: _forWhom(t),
  );

  if (previous == null || previous.isEmpty) return query;

  // Уточнение: в сообщении только тип / район / сумма / условие, без новых
  // слов и без «начни заново» («нужна квартира…», «ищу работу…»).
  final namesTopic = _housingRe.hasMatch(t) || _jobRe.hasMatch(t);
  final hasSlot = district != null ||
      budget != null ||
      type != null ||
      _jobHousingRe.hasMatch(t) ||
      _jobNoExpRe.hasMatch(t) ||
      _jobMealsRe.hasMatch(t);
  final sameTopic = topic == SabrTopic.other || topic == previous.topic;
  if (namesTopic || !hasSlot || !sameTopic || terms.isNotEmpty) return query;

  final job = previous.topic == SabrTopic.job;
  return SabrQuery(
    topic: previous.topic,
    housingType: type ?? previous.housingType,
    district: district ?? previous.district,
    maxPrice: job ? null : (budget?.$1 ?? previous.maxPrice),
    jobHousing: previous.jobHousing || (job && _jobHousingRe.hasMatch(t)),
    jobNoExperience:
        previous.jobNoExperience || (job && _jobNoExpRe.hasMatch(t)),
    jobMeals: previous.jobMeals || (job && _jobMealsRe.hasMatch(t)),
    terms: previous.terms,
    refinement: true,
    offerOrSeek: _offerOrSeek(t) ?? previous.offerOrSeek,
    forWhom: _forWhom(t) ?? previous.forWhom,
  );
}

String? _offerOrSeek(String t) {
  // Какие объявления показать: «квартира керек» → сдача, не чужие заявки.
  final landlord =
      _re('(сдам|сдаю|сдается|сдаётся|берилет|квартирант|жильц|подселю)')
          .hasMatch(t);
  final tenant =
      _re('(ищу|ищем|нужна|нужен|нужно|керек|издеп|издейм|сниму|снимем)')
          .hasMatch(t);
  if (landlord) return 'seek';
  if (tenant) return 'offer';
  return null;
}

String? _forWhom(String t) {
  if (_re('(девушк|женщин|аял|кыз)').hasMatch(t)) return 'female';
  if (_re('(мужчин|парень|жигит|эркек)').hasMatch(t)) return 'male';
  if (_re('(семь[яие]|уй-було|уйбуло)').hasMatch(t)) return 'family';
  return null;
}

int _firstIndex(String text, List<RegExp> patterns) {
  var best = -1;
  for (final re in patterns) {
    final m = re.firstMatch(text);
    if (m != null && (best < 0 || m.start < best)) best = m.start;
  }
  return best;
}
