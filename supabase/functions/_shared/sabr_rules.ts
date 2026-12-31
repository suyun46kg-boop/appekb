/// Правила Dos Ai без сети и без модели: валюта, даты поездок, районы,
/// «предлагают / ищут». Проверка: node --test tools/sabr_chat.test.mjs

export type Row = Record<string, unknown>;

const DAY_MS = 86_400_000;
/** Екатеринбург, UTC+5: «сегодня» считаем по местному времени. */
const LOCAL_OFFSET_MS = 5 * 3_600_000;

function lower(value: unknown): string {
  return String(value ?? '').toLowerCase().replace(/ё/g, 'е');
}

function rowText(row: Row): string {
  return lower(`${row.title ?? ''} ${row.description ?? ''}`);
}

// ---------------------------------------------------------------------------
// Цены: на доске они в рублях
// ---------------------------------------------------------------------------

/** 16000 → «16 000 ₽»; без цены — пустая строка. */
export function priceText(price: unknown): string {
  const n = Number(price);
  if (price == null || price === '' || !Number.isFinite(n) || n <= 0) return '';
  return `${String(Math.round(n)).replace(/\B(?=(\d{3})+$)/g, ' ')} ₽`;
}

/**
 * Модель по-кыргызски пишет «16000 сом», хотя цена в рублях. Меняем на ₽,
 * если про сомы не писали ни человек, ни сами объявления (обмен денег).
 */
export function fixCurrency(reply: string, sources: string[]): string {
  const som = /(^|[^а-яөүң])сом(?:у|ду|го|до|дон|дук|дун)?(?![а-яөүң])/;
  if (sources.some((s) => som.test(lower(s)))) return reply;
  return reply.replace(
    /(\d)(\s*(?:миң|мин|тыс\.?|тысяч[аи]?))?\s*сом(?:ду|го|до|дон|дук|дун|у)?(?![а-яёөүң])/gi,
    (_m, digit: string, thousand?: string) => `${digit}${thousand ?? ''} ₽`,
  );
}

// ---------------------------------------------------------------------------
// Поездки: прошедшие не показываем
// ---------------------------------------------------------------------------

const MONTHS: RegExp[] = [
  /^янв/, /^фев/, /^мар/, /^апр/, /^ма[йя]/, /^июн/,
  /^июл/, /^авг/, /^сен/, /^окт/, /^ноя/, /^дек/,
];

/** Номер местного дня. */
function dayNumber(ms: number): number {
  return Math.floor((ms + LOCAL_OFFSET_MS) / DAY_MS);
}

/** Ближайшая к публикации дата: «5 января» в декабре — это следующий год. */
function resolveDay(day: number, month: number, created: number): number | null {
  if (day < 1 || day > 31) return null;
  const year = new Date(created * DAY_MS).getUTCFullYear();
  let best: number | null = null;
  for (const y of [year - 1, year, year + 1]) {
    const n = Math.floor(Date.UTC(y, month, day) / DAY_MS);
    if (best === null || Math.abs(n - created) < Math.abs(best - created)) best = n;
  }
  return best;
}

function tripDays(text: string, created: number): number[] {
  const days: number[] = [];
  const push = (n: number | null) => {
    if (n !== null) days.push(n);
  };
  // «5 декабрь», «6, 7 декабрь», «1-2-3 декабрь», «2 же 3 декабрда»
  const named =
    /((?:\d{1,2}\s*(?:-|–|—|,|\/|же|жана|или|и)\s*)*\d{1,2})\s*-?\s*(янв|фев|мар(?!ш)|апр|май|мая|июн|июл|авг|сен|окт|ноя|дек)[а-я]*/g;
  for (const m of text.matchAll(named)) {
    const month = MONTHS.findIndex((re) => re.test(m[2]));
    for (const d of m[1].match(/\d{1,2}/g) ?? []) {
      push(resolveDay(Number(d), month, created));
    }
  }
  // «05.12», «5.12.2026»
  for (const m of text.matchAll(/(?<![\d.])(\d{1,2})\.(0[1-9]|1[0-2])(?:\.(?:20)?\d{2})?(?![\d.])/g)) {
    push(resolveDay(Number(m[1]), Number(m[2]) - 1, created));
  }
  if (days.length > 0) return days;
  // «Екб Бишкек 20/21» — соседние числа без месяца
  for (const m of text.matchAll(/(?<![\d.\/])(\d{1,2})\s*[\/-]\s*(\d{1,2})(?![\d.\/])/g)) {
    const a = Number(m[1]);
    const b = Number(m[2]);
    if (a < 4 || b !== a + 1 || b > 31) continue; // «2-3 орун» — это места
    const at = new Date(created * DAY_MS);
    for (const shift of [-1, 0, 1]) {
      const n = Math.floor(
        Date.UTC(at.getUTCFullYear(), at.getUTCMonth() + shift, b) / DAY_MS,
      );
      if (n >= created - 1 && n <= created + 20) days.push(n);
    }
  }
  return days;
}

export function isTaxiRow(row: Row): boolean {
  if (row.ai_topic) return row.ai_topic === 'taxi';
  return [1401, 1402].includes(Number(row.category_id));
}

/** Поездка уже прошла (или объявление о ней слишком старое). */
export function isPastTrip(row: Row, nowMs: number): boolean {
  if (!isTaxiRow(row)) return false;
  const createdMs = Date.parse(String(row.created_at ?? ''));
  if (!Number.isFinite(createdMs)) return false;
  const today = dayNumber(nowMs);
  const created = dayNumber(createdMs);
  const text = rowText(row);

  const days = tripDays(text, created);
  if (days.length > 0) return Math.max(...days) < today;

  const age = today - created;
  // Возят постоянно.
  if (/(кун сайын|күн сайын|кунуго|күнүгө|кунуно|күнүнө|каждый день|ежедневн)/.test(text)) {
    return age > 60;
  }
  if (/(бугун|бүгүн|сегодня)/.test(text)) return age > 1;
  if (/(эртен(?! менен)|эртең(?! менен)|завтра)/.test(text)) return age > 2;
  if (/(жакынкы|на днях|ближайш|срочно)/.test(text)) return age > 7;
  // Разовая поездка без даты или заявка пассажира.
  if (/(чыгам|чыгабыз|чыгат|кетем|кетебиз|выезжа|керек)/.test(text)) return age > 14;
  return age > 45;
}

// ---------------------------------------------------------------------------
// «Предлагают» и «ищут» для услуг и такси
// ---------------------------------------------------------------------------

/** Объявление «сантехник керек» / «машина керек»: человек сам ищет. */
export function isSeekRow(row: Row): boolean {
  if (row.ai_offer_or_seek === 'seek') return true;
  // «Керек болсо чалыңыз» — «если нужно, звоните»: это предложение.
  const title = lower(row.title).replace(/керек\s+бол\S*/g, ' ');
  if (isTaxiRow(row)) {
    return /((машина|такси|унаа|орун)\s*керек|нужн[аоы]\s+(машин|такси)|ищу\s+(машин|такси))/
      .test(title);
  }
  return /(?<![а-яөүң])(керек|ищу|ищем|нужен|нужна|нужно|нужны|требуется|издейм|издейбиз|издеп)(?![а-яөүң])/
    .test(title);
}

/**
 * Какие объявления показать по услугам и такси. Обычно — кто предлагает;
 * мастеру, который ищет заказы, и водителю — кто ищет.
 */
export function wantedSide(message: string, topic: string): 'offer' | 'seek' | null {
  const t = lower(message);
  if (topic === 'services') {
    if (/(предлагаю|оказываю|(ищу|ищем|нужн\S*)\s+(клиент|заказ)|(клиент|заказ)\S*\s+(керек|изде)|кимге\s+\S*\s*керек|кому\s+нуж)/.test(t)) {
      return 'seek';
    }
    return /(нуж|керек|ищу|ищем|изде|найд|найти|тап)/.test(t) ? 'offer' : null;
  }
  if (topic === 'taxi') {
    if (/((ищу|ищем|нужн\S*|возьму)\s+(\d+\s+)?(попутчик(ов|и)|пассажир|людей|человек)|(попутчиктер|пассажир|киши|адам)\S*\s+(керек|изде)|кому\s+нуж|кимге\s+\S*\s*керек)/.test(t)) {
      return 'seek';
    }
    return /(нуж|керек|ищу|ищем|изде|такси|машин|уех|доех|кет)/.test(t) ? 'offer' : null;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Районы
// ---------------------------------------------------------------------------

/** \b в JS не понимает кириллицу, поэтому границы слов — вручную. */
export const DISTRICT_RE: [string, RegExp][] = [
  ['uralmash', /уралмаш/],
  ['elmash', /эль?маш/],
  ['himmash', /химмаш/],
  ['botanika', /ботани/],
  ['akadem', /академ/],
  ['viz', /(?<![а-яөүң])виз(?:е|а|у|да|дан|ден)?(?![а-яөүң])/],
  ['vtorchermet', /вторчермет|вторчик/],
  ['zhbi', /(?<![а-яөүң])жби/],
  ['center', /центр|борбор/],
  ['uktus', /уктус/],
  ['sortirovka', /сортиров/],
  ['avtovokzal', /автовокзал/],
  ['vokzal', /(?<!авто)вокзал/],
  ['pionerka', /пионер/],
  ['shartash', /шарташ/],
  ['elizavet', /елизавет/],
];

export function isInDistrict(row: Row, district: string): boolean {
  if (row.ai_district === district) return true;
  let text = lower(`${row.title ?? ''} ${row.description ?? ''} ${row.city ?? ''}`);
  if (district === 'center') {
    // «Торговый центр» и «борбордук» — не район.
    text = text.replace(/(торгов|бизнес|миграцион|медицин|учебн|визов)\S*[\s-]+центр\S*/g, ' ');
  }
  const re = DISTRICT_RE.find(([id]) => id === district)?.[1];
  return re ? re.test(text) : false;
}

// ---------------------------------------------------------------------------
// Работа с жильём
// ---------------------------------------------------------------------------

const JOB_HOUSING_RE =
  /(жиль|прожива|общежит|жатакана|турак жай|жатаар жай|вахт)/;
const NO_HOUSING_RE = /(без (жиль|прожива)|(жиль[ея]|проживани[ея]) не )/;

/** Человек просит работу именно с жильём. */
export function wantsJobHousing(message: string): boolean {
  const t = lower(message);
  return JOB_HOUSING_RE.test(t) && !NO_HOUSING_RE.test(t);
}

/** В вакансии обещают жильё. */
export function jobOffersHousing(row: Row): boolean {
  const t = rowText(row);
  return JOB_HOUSING_RE.test(t) && !NO_HOUSING_RE.test(t);
}
