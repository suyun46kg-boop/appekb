/** Local smoke for heuristicFromMessage rules (no LLM). Run: node tools/_test_understand_phrases.mjs */

const districts = new Set([
  'uralmash', 'elmash', 'himmash', 'botanika', 'akadem', 'viz',
  'vtorchermet', 'zhbi', 'center', 'uktus', 'sortirovka', 'avtovokzal',
  'vokzal', 'pionerka', 'shartash', 'elizavet',
]);

function heuristicFromMessage(message, districts) {
  const t = message
    .toLowerCase()
    .replace(/ё/g, 'е')
    .replace(/\s+/g, ' ')
    .trim();
  const isShort = t.split(/\s+/).filter(Boolean).length <= 4;

  const jobWithHousing =
    /(работ|жумуш|вакан|халтур|подработ).{0,24}(жиль|турак|батир|квартир)/.test(t) ||
    /(жиль|турак|батир|квартир).{0,24}(работ|жумуш|вакан)/.test(t) ||
    /турак\s*жайы\s*менен\s*жумуш/.test(t);

  const housing =
    !jobWithHousing &&
    /(квартир|комнат|койк|жиль[её]|батир|б[оө]лм|орун|студи|однушк|двушк|шерик|гостиниц|сниму|сдам|сдае|берилет|керек.*батир|батир.*керек)/
      .test(t);
  const job =
    jobWithHousing ||
    /(работ|вакан|жумуш|подработ|халтур|дворник|грузчик|смена|вахт|иш\b|эмгек)/
      .test(t);
  const taxi =
    /(такс|границ|манас|бишкек.?екб|екб.?бишкек|екб.?кж|попутчик|кж\b|байт[её]к)/
      .test(t);
  const auto =
    !taxi &&
    /(авто|машин|запчаст|двигател|аренд[аы] авто|киа\b|тойота|хундай|hyundai|bmw|мерседес|шина\b|дисков)/
      .test(t);
  const services =
    /(услуг|ремонт(?!.*авто)|красот|строител|детск|развлеч|макияж|ресниц|парикмах|сантех|электрик|няня|уборк)/
      .test(t);
  const sell = /(сатылат|прода[еёю]|купл[юю]|одежд|телефон сат|айфон|samsung)/
    .test(t);

  let topic;
  if (taxi) topic = 'taxi';
  else if (jobWithHousing) topic = 'job';
  else if (housing && job) {
    const hi = t.search(/квартир|батир|комнат|койк|жиль/);
    const ji = t.search(/работ|жумуш|вакан|халтур/);
    topic = hi >= 0 && (ji < 0 || hi <= ji) ? 'housing' : 'job';
  } else if (housing) topic = 'housing';
  else if (job) topic = 'job';
  else if (auto) topic = 'auto';
  else if (sell) topic = 'sell';
  else if (services) topic = 'services';
  else if (t.length >= 2) topic = 'other';

  const topicChange = !!(
    taxi || jobWithHousing || housing || job || auto || sell || services
  );

  let subtype;
  if (/(койк|хостел|орун|шерик|бир бала|бир кыз)/.test(t)) subtype = 'bed';
  else if (/(комнат|б[оө]лм)/.test(t) && !/(квартир|батир)/.test(t)) subtype = 'room';
  else if (/(студи)/.test(t)) subtype = 'studio';
  else if (/(однушк|двушк|квартир|батир|отдельн)/.test(t)) subtype = 'flat';

  let offer_or_seek;
  if (/(ищу|ищем|нужна|нужен|нужно|керек|издеп|издейм|сниму|снимем)/.test(t)) {
    offer_or_seek = 'seek';
  } else if (/(сдам|сдаю|сдается|сдаётся|берилет|продаю|сатылат|отда[мё])/.test(t)) {
    offer_or_seek = 'offer';
  }

  const names = [
    ['uralmash', /уралмаш/],
    ['elmash', /эль?маш/],
    ['himmash', /химмаш/],
    ['botanika', /ботани/],
    ['akadem', /академ/],
    ['viz', /\bвиз\b/],
    ['vtorchermet', /вторчермет|вторчик/],
    ['zhbi', /\bжби\b/],
    ['center', /центр|борбор/],
    ['uktus', /уктус/],
    ['sortirovka', /сортиров/],
    ['avtovokzal', /автовокзал/],
    ['vokzal', /вокзал/],
  ];
  let district;
  for (const [id, re] of names) {
    if (districts.has(id) && re.test(t)) {
      district = id;
      break;
    }
  }

  return { topic, subtype, district, offer_or_seek, isShort, topicChange };
}

function merge(message, previous) {
  const hint = heuristicFromMessage(message, districts);
  const hasPrevious = !!(previous.topic && previous.topic !== 'other') ||
    !!previous.subtype ||
    !!previous.district;
  const refinementOnly = hasPrevious &&
    !hint.topicChange &&
    (hint.isShort || !hint.topic || hint.topic === previous.topic);

  let topic;
  if (refinementOnly && previous.topic) topic = previous.topic;
  else if (hint.topicChange && hint.topic) topic = hint.topic;
  else topic = hint.topic || previous.topic || 'other';

  let subtype = null;
  if (topic === 'housing') {
    subtype = hint.subtype || previous.subtype || null;
  }
  const district = hint.district || previous.district || null;
  const offer_or_seek = topic === 'housing'
    ? (hint.offer_or_seek || previous.offer_or_seek || 'offer')
    : null;
  return { topic, subtype, district, offer_or_seek };
}

const cases = [
  ['койка на Уралмаше', { topic: 'housing', subtype: 'bed', district: 'uralmash' }],
  ['ищу комнату на Эльмаше', { topic: 'housing', subtype: 'room', district: 'elmash', offer_or_seek: 'seek' }],
  ['батир керек', { topic: 'housing', subtype: 'flat' }],
  ['жумуш керек', { topic: 'job' }],
  ['работа с жильём', { topic: 'job' }],
  ['турак жайы менен жумуш', { topic: 'job' }],
  ['такси на Манас', { topic: 'taxi' }],
  ['граница Бишкек', { topic: 'taxi' }],
  ['сатылат айфон', { topic: 'sell' }],
  ['запчасти киа', { topic: 'auto' }],
  ['макияж ресницы', { topic: 'services' }],
  ['халтура дворник', { topic: 'job' }],
];

let fail = 0;
for (const [msg, expect] of cases) {
  const got = merge(msg, {});
  const bad = Object.entries(expect).filter(([k, v]) => got[k] !== v);
  if (bad.length) {
    fail++;
    console.log('FAIL', msg, 'got', got, 'want', expect);
  } else {
    console.log('ok', msg, '→', got.topic, got.subtype ?? '-', got.district ?? '-');
  }
}

// refinement: previous housing, short «на Эльмаше»
const prev = { topic: 'housing', subtype: 'bed', district: 'uralmash', offer_or_seek: 'seek' };
const refined = merge('на Эльмаше', prev);
if (refined.topic !== 'housing' || refined.subtype !== 'bed' || refined.district !== 'elmash') {
  fail++;
  console.log('FAIL refine', refined);
} else {
  console.log('ok refine «на Эльмаше» keeps housing/bed → elmash');
}

const switchTopic = merge('нужна работа', prev);
if (switchTopic.topic !== 'job') {
  fail++;
  console.log('FAIL switch', switchTopic);
} else {
  console.log('ok switch «нужна работа» → job');
}

console.log(fail ? `\n${fail} failed` : '\nall passed');
process.exit(fail ? 1 : 0);
