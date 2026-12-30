/// Чат Sabr AI: понимает запрос → ищет в базе → отдаёт текст и карточки.
/// Модель: GigaChat → Grok → DeepSeek → заглушка.
/// Выбор в админке: admin-content set_llm_settings / sabr_config.llm_settings.
/// Клиент: Supabase.functions.invoke('sabr-chat', { body: {...} }).

import {
  complete,
  extractJson,
  type LlmMessage,
} from '../_shared/llm.ts';
import {
  corsHeaders,
  districtIdSet,
  jsonResponse,
  loadLlmSettings,
  loadPrompt,
  supabaseAdmin,
} from '../_shared/sabr.ts';

type ChatBody = {
  message?: string;
  locale?: string;
  history?: { role: string; content: string }[];
  conditions?: Record<string, unknown>;
  seen_ids?: string[];
  shown_listings?: { id?: string; title?: string; price?: string; city?: string }[];
  device_id?: string;
};

type Conditions = {
  topic?: string;
  subtype?: string | null;
  district?: string | null;
  for_whom?: string | null;
  offer_or_seek?: string | null;
  /** Слова для полнотекстового поиска по всей доске. */
  search_text?: string | null;
  max_price?: number | null;
  prefer_cheaper?: boolean;
  want_more?: boolean;
  exclude_ids?: string[];
};

const LISTING_FIELDS =
  'id, user_id, title, description, price, city, created_at, img, images, category_id, category_name, origin, moderation_status, ai_topic, ai_subtype, ai_district, ai_for_whom, ai_offer_or_seek';

function publicListings(items: Record<string, unknown>[]): Record<string, unknown>[] {
  return items
    .filter((row) => {
      const status = row.moderation_status;
      return status == null || status === 'active';
    })
    .map((row) => {
      const { phonnumber: _phone, moderation_status: _status, ...rest } = row;
      return rest;
    });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const body = (await req.json()) as ChatBody;
    const message = (body.message ?? '').trim().slice(0, 2000);
    const history = normalizeHistory(body.history ?? []);
    const shownListings = Array.isArray(body.shown_listings)
      ? body.shown_listings.slice(0, 8)
      : [];
    if (!message) return jsonResponse({ error: 'message is required' }, 400);

    const ky = (body.locale ?? '').toLowerCase().startsWith('ky');
    const supabase = supabaseAdmin();
    await loadLlmSettings(supabase);
    const districts = await districtIdSet(supabase);
    const prompt = await loadPrompt(supabase, 'assistant_prompt');

    const previous = (body.conditions ?? {}) as Conditions;
    if (previous.max_price != null) {
      previous.max_price = Number(previous.max_price) || null;
    }
    const understood = await understandMessage(
      message,
      previous,
      history,
      prompt,
      districts,
      shownListings,
    );

    if (understood.intent === 'chat') {
      const paragraphs = await composeChatReply({
        message,
        prompt,
        ky,
        history,
        provider: understood.provider,
      });
      return jsonResponse({
        provider: understood.provider,
        intent: 'chat',
        paragraphs,
        slots: [],
        choices: [],
        found_label: '',
        district_empty: false,
        conditions: previous,
        listings: [],
      });
    }

    const conditions = {
      ...understood.conditions,
      exclude_ids: Array.isArray(body.seen_ids)
        ? body.seen_ids.map(String).slice(0, 40)
        : [],
    };
    const found = await searchWithRetry(supabase, conditions, message);
    const search = await keepFittingListings(
      supabase,
      message,
      understood.conditions,
      found,
      understood.provider,
    );
    // Раньше текст всегда был шаблоном (как на телефоне). Теперь реплику
    // пишет модель; карточки по-прежнему только из базы.
    const paragraphs = await composeReply({
      message,
      prompt,
      ky,
      understood,
      search,
      history,
      shownListings,
    });
    const slots = buildSlots(understood.conditions, ky);
    const choices = understood.ask_type ? typeChoices(ky) : [];
    const provider = understood.provider;

    if (search.items.length === 0) {
      await supabase.from('sabr_query_log').insert({
        message,
        topic: understood.conditions.topic ?? 'other',
        result_count: 0,
        provider,
        device_id: body.device_id?.slice(0, 64) ?? null,
        props: { conditions: understood.conditions },
      });
    }

    return jsonResponse({
      provider,
      intent: 'search',
      paragraphs,
      slots,
      choices,
      found_label: foundLabel(search, understood.conditions, ky),
      district_empty: search.district_empty,
      conditions: understood.conditions,
      listings: publicListings(search.items),
    });
  } catch (e) {
    console.error('sabr-chat failed', e);
    return jsonResponse(
      { error: e instanceof Error ? e.message : 'chat failed' },
      500,
    );
  }
});

const TOPIC_SET = new Set([
  'housing',
  'job',
  'auto',
  'services',
  'sell',
  'taxi',
  'other',
]);

function normalizeHistory(
  history: { role: string; content: string }[],
): { role: string; content: string }[] {
  return history
    .filter((h) => String(h.content ?? '').trim())
    .slice(-40)
    .map((h) => ({
      role: h.role === 'assistant' ? 'assistant' : 'user',
      content: String(h.content ?? '').slice(0, 2000),
    }));
}

function shownListingsText(
  listings: { id?: string; title?: string; price?: string; city?: string }[],
): string {
  if (!listings.length) return 'нет';
  return listings
    .map((row, i) =>
      `${i + 1}. ${row.title ?? ''}${row.price ? ` — ${row.price}` : ''}${
        row.city ? ` (${row.city})` : ''
      }`
    )
    .join('\n');
}

async function understandMessage(
  message: string,
  previous: Conditions,
  history: { role: string; content: string }[],
  prompt: string,
  districts: Set<string>,
  shownListings: { id?: string; title?: string; price?: string; city?: string }[],
): Promise<{
  conditions: Conditions;
  ask_type: boolean;
  provider: string;
  intent: 'chat' | 'search';
}> {
  const messages: LlmMessage[] = [
    {
      role: 'system',
      content: `${prompt || 'Ты помощник поиска объявлений Dos Ai.'}

Верни только JSON:
{
  "intent": "chat|search",
  "topic": "housing|job|auto|services|sell|taxi|other",
  "subtype": "bed|room|flat|studio|null",
  "district": "id района или null",
  "for_whom": "male|female|family|any|null",
  "offer_or_seek": "offer|seek|null",
  "search_text": "2-6 ключевых слов для поиска по всей доске",
  "max_price": number|null,
  "ask_type": true/false
}

Правила:
0. intent=chat — человек просто пишет: приветствие, спасибо, вопрос про тебя, болтовня. Объявления не ищи. intent=search — человек ищет объявление или уточняет прошлый поиск.
1. Любые объявления: жильё, работа/жумуш/халтура, авто, услуги, продажа/сатылат, такси/граница/Манас.
2. topic=taxi: такси, граница, Манас, Бишкек–Екб, попутчик на границу. Не путай с авто/запчастями.
3. «Работа с жильём» / «турак жайы менен жумуш» → topic=job, не housing.
4. Читай весь разговор, не только последнюю фразу. Местоимения и короткие реплики («это», «второе», «там», «а дешевле», «ещё») относятся к прошлому поиску и показанным объявлениям.
5. Уточнения в чате («на Эльмаше», «комната», «ищу», «до 15 тысяч»): сохрани прошлый topic/subtype, дополни поля. Меняй topic только при явных словах новой темы.
6. subtype только для housing (bed|room|flat|studio). Иначе null.
7. ask_type=true только если topic=housing и subtype неизвестен.
8. offer_or_seek — какие объявления показать, не намерение человека. «квартира керек» / «нужна квартира» / «сниму» → offer (показать тех, кто сдаёт). «сдаю» / «сдам» / «ищу квартиранта» → seek (показать тех, кто ищет).
9. search_text — 2–6 слов без стоп-слов (и/в/на/мне/керек…), рус/кыргыз.
10. max_price — верхняя цена в рублях, если человек назвал сумму. Иначе null.
11. «дешевле», «ещё», «покажи ещё» — уточнение прошлого поиска, topic не сбрасывай.
12. Район — только id из списка.
Районы: ${[...districts].slice(0, 40).join(', ')}.
Прошлые условия: ${JSON.stringify(previous)}.
Объявления, которые уже показали:
${shownListingsText(shownListings)}`,
    },
    ...history.map((h) => ({
      role: (h.role === 'assistant' ? 'assistant' : 'user') as 'user' | 'assistant',
      content: h.content,
    })),
    { role: 'user', content: message },
  ];

  const result = await complete(messages, { json: true, temperature: 0 });
  let raw: Record<string, unknown> = {};
  try {
    raw = extractJson(result.text) as Record<string, unknown>;
  } catch {
    raw = {};
  }

  const hint = heuristicFromMessage(message, districts);
  const hasPrevious = !!(previous.topic && previous.topic !== 'other') ||
    !!previous.subtype ||
    !!previous.district;

  // Короткая реплика без новой темы → уточнение, не сброс.
  const refinementOnly = hasPrevious &&
    !hint.topicChange &&
    (hint.isShort || !hint.topic || hint.topic === previous.topic);

  let topic: string;
  if (refinementOnly && previous.topic && TOPIC_SET.has(previous.topic)) {
    topic = previous.topic;
  } else if (TOPIC_SET.has(String(raw.topic))) {
    topic = String(raw.topic);
  } else if (hint.topic) {
    topic = hint.topic;
  } else {
    topic = previous.topic && TOPIC_SET.has(previous.topic)
      ? previous.topic
      : 'other';
  }
  // Эвристика важнее «other» от модели.
  if ((topic === 'other' || !TOPIC_SET.has(topic)) && hint.topic) {
    topic = hint.topic;
  }
  // Явная смена темы по словам пользователя.
  if (hint.topicChange && hint.topic) topic = hint.topic;

  let subtype: string | null = null;
  if (topic === 'housing') {
    if (['bed', 'room', 'flat', 'studio'].includes(String(raw.subtype))) {
      subtype = String(raw.subtype);
    } else if (hint.subtype) {
      subtype = hint.subtype;
    } else if (previous.subtype) {
      subtype = previous.subtype;
    }
  }

  let district = typeof raw.district === 'string' && districts.has(raw.district)
    ? raw.district
    : null;
  if (!district && hint.district) district = hint.district;
  if (!district && previous.district) district = previous.district;

  let forWhom: string | null = ['male', 'female', 'family', 'any'].includes(
      String(raw.for_whom),
    )
    ? String(raw.for_whom)
    : null;
  if (!forWhom && previous.for_whom) forWhom = previous.for_whom;

  let offerOrSeek: string | null = null;
  if (topic === 'housing') {
    // hint уже переводит «керек» в offer: человеку нужны объявления о сдаче.
    if (hint.offer_or_seek) {
      offerOrSeek = hint.offer_or_seek;
    } else if (previous.offer_or_seek) {
      offerOrSeek = previous.offer_or_seek;
    } else {
      // «квартира» без «сдаю» — человек ищет жильё, показываем сдачу.
      offerOrSeek = 'offer';
    }
  }

  const searchText =
    (typeof raw.search_text === 'string' && raw.search_text.trim()) ||
    hint.search_text ||
    previous.search_text ||
    message.slice(0, 80);

  const follow = followUpFromMessage(message);
  const maxPrice = parseMaxPrice(message) ??
    (typeof raw.max_price === 'number' ? raw.max_price : null) ??
    previous.max_price ??
    null;

  const conditions: Conditions = {
    topic,
    subtype,
    district,
    for_whom: forWhom,
    offer_or_seek: offerOrSeek,
    search_text: searchText,
    max_price: follow.cheaper && maxPrice
      ? Math.max(1000, Math.round(maxPrice * 0.85))
      : maxPrice,
    prefer_cheaper: follow.cheaper,
    want_more: follow.more,
  };
  const ask_type = topic === 'housing' && !subtype && raw.ask_type !== false;
  const intent = decideIntent(message, raw.intent, hint, previous, follow);
  return { conditions, ask_type, provider: result.provider, intent };
}

function decideIntent(
  message: string,
  rawIntent: unknown,
  hint: { topic?: string; topicChange?: boolean; district?: string; subtype?: string; search_text?: string },
  previous: Conditions,
  follow: { cheaper: boolean; more: boolean },
): 'chat' | 'search' {
  const hasPrev = !!(previous.topic && previous.topic !== 'other') ||
    !!previous.search_text ||
    !!previous.subtype ||
    !!previous.district;
  const listingWords = !!hint.topicChange;
  const refinement = hasPrev && (
    follow.cheaper ||
    follow.more ||
    !!hint.district ||
    !!hint.subtype ||
    parseMaxPrice(message) != null
  );
  if (listingWords || refinement) return 'search';
  if (isSmallTalk(message)) return 'chat';
  if (rawIntent === 'chat') return 'chat';
  if (rawIntent === 'search' && leftoverSearchWords(message).length > 0) {
    return 'search';
  }
  return 'chat';
}

const CHAT_WORDS = new Set([
  'привет', 'здравствуй', 'здравствуйте', 'салам', 'саламатсызбы', 'саламатсыздарбы',
  'добрый', 'день', 'утро', 'вечер', 'как', 'дела', 'ты', 'вы', 'кто', 'что',
  'умеешь', 'умеете', 'можешь', 'можете', 'тебя', 'вас', 'зовут', 'спасибо',
  'рахмат', 'пожалуйста', 'пока', 'хорошо', 'ладно', 'ок', 'окей', 'понял',
  'поняла', 'ясно', 'ага', 'да', 'нет', 'помоги', 'помогите', 'подскажи',
  'подскажите', 'расскажи', 'расскажите', 'работаешь', 'работаете', 'живой',
  'тут', 'здесь', 'алло', 'hello', 'hi', 'hey',
]);

function leftoverSearchWords(message: string): string[] {
  return message
    .toLowerCase()
    .replace(/ё/g, 'е')
    .split(/[^a-zA-Zа-яА-ЯёЁөүң0-9]+/)
    .filter((w) => w.length >= 3 && !CHAT_WORDS.has(w));
}

function isSmallTalk(message: string): boolean {
  return leftoverSearchWords(message).length === 0;
}

function heuristicFromMessage(
  message: string,
  districts: Set<string>,
): {
  topic?: string;
  subtype?: string;
  district?: string;
  offer_or_seek?: string;
  search_text?: string;
  isShort?: boolean;
  topicChange?: boolean;
} {
  const t = message
    .toLowerCase()
    .replace(/ё/g, 'е')
    .replace(/\s+/g, ' ')
    .trim();
  const isShort = t.split(/\s+/).filter(Boolean).length <= 4;

  // «Работа с жильём» — работа, не жильё.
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

  let topic: string | undefined;
  // Приоритет: taxi > housing/job (если оба) по явным словам; иначе housing перед job.
  if (taxi) topic = 'taxi';
  else if (jobWithHousing) topic = 'job';
  else if (housing && job) {
    // «квартира рядом с работой» → housing; иначе кто раньше в строке.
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

  let subtype: string | undefined;
  if (/(койк|хостел|орун|шерик|бир бала|бир кыз)/.test(t)) subtype = 'bed';
  else if (/(комнат|б[оө]лм)/.test(t) && !/(квартир|батир)/.test(t)) {
    subtype = 'room';
  } else if (/(студи)/.test(t)) subtype = 'studio';
  else if (/(однушк|двушк|квартир|батир|отдельн)/.test(t)) subtype = 'flat';

  let offer_or_seek: string | undefined;
  // Поле = какие объявления показать. «Квартира керек» → сдача, не чужие заявки.
  const landlord =
    /(сдам|сдаю|сдается|сдаётся|берилет|квартирант|жильц|подселю|отда[мю])/.test(t);
  const tenant =
    /(ищу|ищем|нужна|нужен|нужно|керек|издеп|издейм|сниму|снимем)/.test(t);
  if (landlord) {
    offer_or_seek = 'seek';
  } else if (tenant) {
    offer_or_seek = 'offer';
  }

  const names: [string, RegExp][] = [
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
    ['pionerka', /пионер/],
    ['shartash', /шарташ/],
    ['elizavet', /елизавет/],
  ];
  let district: string | undefined;
  for (const [id, re] of names) {
    if (districts.has(id) && re.test(t)) {
      district = id;
      break;
    }
  }

  const stop = new Set([
    'и', 'в', 'на', 'по', 'для', 'это', 'мне', 'нужен', 'нужна', 'нужно', 'ищу',
    'ищем', 'есть', 'пожалуйста', 'мага', 'бизге', 'керек', 'издеп', 'жатам',
    'the', 'a', 'an',
  ]);
  const search_text = t
    .split(/[^a-zA-Zа-яА-ЯёЁөүң0-9]+/)
    .filter((w) => w.length >= 2 && !stop.has(w))
    .slice(0, 6)
    .join(' ');

  return {
    topic,
    subtype,
    district,
    offer_or_seek,
    search_text,
    isShort,
    topicChange,
  };
}

/**
 * Категории с живой выборки ~300 свежих объявлений:
 * 301 жильё сдают, 302 ищут, 202 работа, 1401 такси граница, 9 сатылат…
 * AI-метки почти пустые → опираемся на category_id + текст title/description.
 */
const JOB_CATEGORY_IDS = [202, 201, 5];
const HOUSING_OFFER_IDS = [3, 301, 12]; // + гостиница
const HOUSING_SEEK_IDS = [302];
const AUTO_CATEGORY_IDS = [101, 104, 105, 106, 107];
const SERVICES_CATEGORY_IDS = [4, 6, 7, 8, 13];
const SELL_CATEGORY_IDS = [9, 11];
const TAXI_CATEGORY_IDS = [1401, 1402];

const SUBTYPE_RE: Record<string, RegExp> = {
  bed: /койк|орун|шерик|хостел|бир бала|бир кыз|место в/,
  room: /комнат|бөлм|болм/,
  flat: /квартир|батир|студи|однушк|двушк|отдельн/,
  studio: /студи/,
};

function listingBlob(row: Record<string, unknown>): string {
  return `${row.title ?? ''} ${row.description ?? ''} ${row.category_name ?? ''}`
    .toLowerCase()
    .replace(/ё/g, 'е');
}

function isSeekHousingListing(row: Record<string, unknown>): boolean {
  if (Number(row.category_id) === 302) return true;
  if (row.ai_offer_or_seek === 'seek') return true;
  const title = String(row.title ?? '').toLowerCase().replace(/ё/g, 'е');
  if (/(алабыз|шерик|сдам|сдаю|сдается|сдаётся|берилет|подселю)/.test(title)) {
    return false;
  }
  return /(керек|сниму|снимем|ищу квартир|ищу комнат|ищу койк|батир изде|издеп жат)/
    .test(title);
}

function filterHousingSide(
  items: Record<string, unknown>[],
  seekListings: boolean,
): Record<string, unknown>[] {
  return items.filter((row) =>
    seekListings ? isSeekHousingListing(row) : !isSeekHousingListing(row)
  );
}

function filterBySubtype(
  items: Record<string, unknown>[],
  subtype: string | null | undefined,
): Record<string, unknown>[] {
  if (!subtype) return items;
  const re = SUBTYPE_RE[subtype];
  if (!re) return items;
  const hit = items.filter((row) => {
    if (row.ai_subtype === subtype) return true;
    if (subtype === 'flat' && row.ai_subtype === 'studio') return true;
    return re.test(listingBlob(row));
  });
  return hit.length > 0 ? hit : items;
}

function filterByDistrict(
  items: Record<string, unknown>[],
  district: string | null | undefined,
): { items: Record<string, unknown>[]; district_empty: boolean } {
  if (!district) return { items, district_empty: false };
  const stem = district.toLowerCase();
  const hit = items.filter((row) => {
    if (row.ai_district === district) return true;
    return listingBlob(row).includes(stem);
  });
  if (hit.length > 0) return { items: hit, district_empty: false };
  return { items, district_empty: true };
}

function rankByText(
  items: Record<string, unknown>[],
  text: string,
): Record<string, unknown>[] {
  const words = text
    .toLowerCase()
    .replace(/ё/g, 'е')
    .split(/[^a-zA-Zа-яА-Яөүң0-9]+/)
    .filter((w) => w.length >= 2);
  if (words.length === 0) return items;
  const scored = items.map((row) => {
    const b = listingBlob(row);
    let score = 0;
    for (const w of words) {
      if (b.includes(w)) score += 2;
      if (String(row.title ?? '').toLowerCase().includes(w)) score += 3;
    }
    return { row, score };
  });
  scored.sort((a, b) => b.score - a.score || 0);
  const withHits = scored.filter((s) => s.score > 0).map((s) => s.row);
  return withHits.length > 0 ? withHits : items;
}

function listingTime(row: Record<string, unknown>): number {
  const raw = row.created_at;
  const ms = raw ? Date.parse(String(raw)) : 0;
  return Number.isFinite(ms) ? ms : 0;
}

function sortByNewest(
  items: Record<string, unknown>[],
): Record<string, unknown>[] {
  return [...items].sort((a, b) => listingTime(b) - listingTime(a));
}

function followUpFromMessage(message: string): { cheaper: boolean; more: boolean } {
  const t = message.toLowerCase().replace(/ё/g, 'е');
  return {
    cheaper: /(дешев|подешев|арзан|дешевле)/.test(t),
    more: /(еще|ещё|дагы|покажи еще|покажи ещё|другие варианты)/.test(t),
  };
}

function parseMaxPrice(message: string): number | null {
  const t = message.toLowerCase().replace(/ё/g, 'е').replace(/\s+/g, ' ');
  const thousand = t.match(/(?:до|чейин|max)?\s*(\d+(?:[.,]\d+)?)\s*(тыс|тысяч|мин|миң)/);
  if (thousand) return Math.round(parseFloat(thousand[1].replace(',', '.')) * 1000);
  const plain = t.match(/(?:до|чейин)\s*(\d{4,6})/);
  if (plain) return parseInt(plain[1], 10);
  return null;
}

function mergeListings(
  ...groups: Record<string, unknown>[][]
): Record<string, unknown>[] {
  const byId = new Map<string, Record<string, unknown>>();
  for (const group of groups) {
    for (const row of group) {
      const id = String(row.id ?? '');
      if (id && !byId.has(id)) byId.set(id, row);
    }
  }
  return sortByNewest([...byId.values()]);
}

function excludeSeen(
  items: Record<string, unknown>[],
  ids: string[] | undefined,
  wantMore: boolean | undefined,
): Record<string, unknown>[] {
  if (!wantMore || !ids?.length) return items;
  const skip = new Set(ids);
  const fresh = items.filter((row) => !skip.has(String(row.id ?? '')));
  return fresh.length > 0 ? fresh : items;
}

function filterByForWhom(
  items: Record<string, unknown>[],
  whom: string | null | undefined,
): Record<string, unknown>[] {
  if (!whom || whom === 'any') return items;
  const hit = items.filter((row) => {
    const value = String(row.ai_for_whom ?? '');
    return !value || value === 'any' || value === 'unspecified' || value === whom;
  });
  return hit.length > 0 ? hit : items;
}

function filterByPrice(
  items: Record<string, unknown>[],
  maxPrice: number | null | undefined,
): Record<string, unknown>[] {
  if (!maxPrice) return items;
  const hit = items.filter((row) => {
    if (row.price == null || row.price === '') return true;
    return Number(row.price) <= maxPrice;
  });
  return hit.length > 0 ? hit : items;
}

function sortCheaper(items: Record<string, unknown>[]): Record<string, unknown>[] {
  return [...items].sort((a, b) => {
    const pa = a.price == null ? Number.POSITIVE_INFINITY : Number(a.price);
    const pb = b.price == null ? Number.POSITIVE_INFINITY : Number(b.price);
    return pa - pb;
  });
}

async function poolForTopic(
  supabase: ReturnType<typeof supabaseAdmin>,
  topic: string,
  categoryIds: number[],
  limit: number,
): Promise<Record<string, unknown>[]> {
  const [tagged, cats] = await Promise.all([
    byAiTopic(supabase, topic, limit),
    byCategories(supabase, categoryIds, limit),
  ]);
  return mergeListings(tagged, cats);
}

async function keepFittingListings(
  supabase: ReturnType<typeof supabaseAdmin>,
  message: string,
  conditions: Conditions,
  found: { items: Record<string, unknown>[]; district_empty: boolean },
  provider: string,
): Promise<{ items: Record<string, unknown>[]; district_empty: boolean }> {
  const short = found.items.slice(0, 8);
  if (short.length === 0 || provider === 'stub') return found;

  const kept = await askWhichFit(message, conditions, short);
  if (kept === null) return { items: short, district_empty: found.district_empty };
  if (kept.length > 0) {
    return { items: kept, district_empty: found.district_empty };
  }

  const text = (conditions.search_text || message).trim();
  const byWords = await searchByText(supabase, text);
  const matched = rowsWithWords(byWords.items, text).slice(0, 8);
  if (matched.length === 0) return { items: [], district_empty: false };
  const keptWords = await askWhichFit(message, conditions, matched);
  if (keptWords === null) return { items: matched, district_empty: false };
  return { items: keptWords, district_empty: false };
}

async function askWhichFit(
  message: string,
  conditions: Conditions,
  items: Record<string, unknown>[],
): Promise<Record<string, unknown>[] | null> {
  const lines = items.map((row, i) => {
    const title = String(row.title ?? '').slice(0, 80);
    const desc = String(row.description ?? '').replace(/\s+/g, ' ').slice(0, 120);
    const price = row.price != null ? String(row.price) : '';
    return `${i + 1}. id=${row.id} | ${title}${price ? ` | ${price}` : ''}${desc ? ` | ${desc}` : ''}`;
  });
  try {
    const result = await complete(
      [
        {
          role: 'system',
          content:
            'Проверь объявления для запроса человека. Верни только JSON {"keep":["id"]}. ' +
            'Главное — слова человека, не общая тема. «Таксопарк» — это работа или аренда машины для таксопарка, не поездка в Бишкек. ' +
            '«Сантехник» — это сантехник, не любая услуга. Если слово человека есть в названии или описании, объявление оставляй. ' +
            'Не выдумывай id. Если ни одно не подходит, keep пустой.',
        },
        {
          role: 'user',
          content: JSON.stringify({
            message,
            topic: conditions.topic ?? null,
            search_text: conditions.search_text ?? null,
            listings: lines,
          }),
        },
      ],
      { json: true, temperature: 0 },
    );
    if (result.provider === 'stub') return null;
    const raw = extractJson(result.text) as { keep?: unknown };
    const ids = new Set(
      (Array.isArray(raw.keep) ? raw.keep : []).map((id) => String(id)),
    );
    return items.filter((row) => ids.has(String(row.id ?? '')));
  } catch (e) {
    console.error('sabr keepFitting failed:', e);
    return null;
  }
}

const BROAD_WORDS = new Set([
  'такси', 'манас', 'граница', 'услуги', 'услуга', 'работа', 'жумуш',
  'авто', 'машина', 'сатылат', 'продаю', 'продам', 'нужен', 'нужна',
  'нужно', 'керек', 'ищу', 'ищем',
]);

async function listingsByNamedWord(
  supabase: ReturnType<typeof supabaseAdmin>,
  text: string,
): Promise<Record<string, unknown>[]> {
  const words = text
    .toLowerCase()
    .replace(/ё/g, 'е')
    .split(/[^a-zA-Zа-яА-Яөүң0-9]+/)
    .filter((word) => word.length >= 4);
  const named = words.filter((word) => !BROAD_WORDS.has(word));
  if (named.length === 0) return [];
  const found = await searchByText(supabase, named.join(' '));
  return rowsWithWords(found.items, named.join(' '));
}

function rowsWithWords(
  items: Record<string, unknown>[],
  text: string,
): Record<string, unknown>[] {
  const words = text
    .toLowerCase()
    .replace(/ё/g, 'е')
    .split(/[^a-zA-Zа-яА-Яөүң0-9]+/)
    .filter((w) => w.length >= 3);
  if (words.length === 0) return [];
  return items.filter((row) => {
    const blob = `${row.title ?? ''} ${row.description ?? ''}`.toLowerCase().replace(/ё/g, 'е');
    const hits = words.filter((word) => blob.includes(word)).length;
    return words.length >= 2 ? hits >= 2 : hits >= 1;
  });
}

async function searchWithRetry(
  supabase: ReturnType<typeof supabaseAdmin>,
  c: Conditions,
  message: string,
): Promise<{ items: Record<string, unknown>[]; district_empty: boolean }> {
  const first = await searchListings(supabase, c, message);
  first.items = excludeSeen(first.items, c.exclude_ids, c.want_more);
  if (first.items.length >= 3 && !first.district_empty) return first;

  const relaxed: Conditions = {
    ...c,
    subtype: first.items.length === 0 ? null : c.subtype,
    district: first.items.length === 0 || first.district_empty ? null : c.district,
    for_whom: first.items.length === 0 ? null : c.for_whom,
  };
  const second = await searchListings(supabase, relaxed, message);
  second.items = excludeSeen(second.items, c.exclude_ids, c.want_more);
  if (second.items.length > first.items.length) {
    return {
      items: second.items,
      district_empty: first.district_empty || !!c.district,
    };
  }
  if (first.items.length === 0) {
    const text = (c.search_text || message).trim();
    const fallback = await searchByText(supabase, text);
    let items = excludeSeen(fallback.items, c.exclude_ids, c.want_more);
    if (c.topic === 'housing') {
      items = filterHousingSide(items, c.offer_or_seek === 'seek');
    }
    return {
      items: sortByNewest(items).slice(0, 20),
      district_empty: first.district_empty,
    };
  }
  return first;
}

async function searchListings(
  supabase: ReturnType<typeof supabaseAdmin>,
  c: Conditions,
  message: string,
): Promise<{ items: Record<string, unknown>[]; district_empty: boolean }> {
  const text = (c.search_text || message).trim().slice(0, 80);

  const finish = (
    items: Record<string, unknown>[],
    districtEmpty: boolean,
  ) => {
    let next = filterByPrice(items, c.max_price);
    next = excludeSeen(next, c.exclude_ids, c.want_more);
    next = c.prefer_cheaper ? sortCheaper(next) : sortByNewest(next);
    return { items: next.slice(0, 20), district_empty: districtEmpty };
  };

  if (c.topic && c.topic !== 'housing' && c.topic !== 'other') {
    const named = await listingsByNamedWord(supabase, text);
    if (named.length > 0) return finish(named, false);
  }

  if (c.topic === 'taxi') {
    const items = await poolForTopic(supabase, 'taxi', TAXI_CATEGORY_IDS, 80);
    if (items.length > 0) return finish(items, false);
    return searchByText(supabase, text || 'такси манас');
  }

  if (c.topic === 'job') {
    const items = await poolForTopic(supabase, 'job', JOB_CATEGORY_IDS, 80);
    if (items.length > 0) return finish(items, false);
    return searchByText(supabase, text || 'работа жумуш');
  }

  if (c.topic === 'auto') {
    const items = await poolForTopic(supabase, 'auto', AUTO_CATEGORY_IDS, 80);
    if (items.length > 0) return finish(items, false);
    return searchByText(supabase, text || 'авто');
  }

  if (c.topic === 'services') {
    const items = await poolForTopic(supabase, 'services', SERVICES_CATEGORY_IDS, 80);
    if (items.length > 0) return finish(items, false);
    return searchByText(supabase, text || 'услуги');
  }

  if (c.topic === 'sell') {
    const items = await poolForTopic(supabase, 'sell', SELL_CATEGORY_IDS, 80);
    if (items.length > 0) return finish(items, false);
    return searchByText(supabase, text || 'сатылат');
  }

  if (c.topic === 'housing') {
    const seek = c.offer_or_seek === 'seek';
    let items = await poolForTopic(
      supabase,
      'housing',
      seek ? HOUSING_SEEK_IDS : HOUSING_OFFER_IDS,
      80,
    );
    items = filterHousingSide(items, seek);
    items = filterBySubtype(items, c.subtype);
    items = filterByForWhom(items, c.for_whom);
    const districted = filterByDistrict(items, c.district);
    items = districted.items;
    if (items.length > 0) return finish(items, districted.district_empty);
    // Запас: sabr_search (если метки появятся) + общий текст.
    const { data: byFields, error } = await supabase.rpc('sabr_search', {
      p_subtype: c.subtype,
      p_offer_or_seek: seek ? 'seek' : 'offer',
      p_for_whom: c.for_whom,
      p_district: c.district,
      p_period_days: null,
      p_limit: 20,
    });
    if (!error && Array.isArray(byFields) && byFields.length > 0) {
      return finish(
        filterHousingSide(
          publicListings(byFields as Record<string, unknown>[]),
          seek,
        ),
        false,
      );
    }
    const byText = await searchByText(supabase, text || 'квартира');
    return finish(filterHousingSide(byText.items, seek), byText.district_empty);
  }

  // other — полнотекст по всей доске + лёгкий ранжир
  const found = await searchByText(supabase, text);
  return finish(found.items, false);
}

async function byCategories(
  supabase: ReturnType<typeof supabaseAdmin>,
  ids: number[],
  limit = 20,
): Promise<Record<string, unknown>[]> {
  const { data } = await supabase
    .from('listings')
    .select(LISTING_FIELDS)
    .eq('moderation_status', 'active')
    .in('category_id', ids)
    .order('created_at', { ascending: false })
    .limit(limit);
  return (data ?? []) as Record<string, unknown>[];
}

async function byAiTopic(
  supabase: ReturnType<typeof supabaseAdmin>,
  topic: string,
  limit = 20,
): Promise<Record<string, unknown>[]> {
  const { data } = await supabase
    .from('listings')
    .select(LISTING_FIELDS)
    .eq('moderation_status', 'active')
    .eq('ai_topic', topic)
    .order('created_at', { ascending: false })
    .limit(limit);
  return (data ?? []) as Record<string, unknown>[];
}

async function searchByText(
  supabase: ReturnType<typeof supabaseAdmin>,
  text: string,
): Promise<{ items: Record<string, unknown>[]; district_empty: boolean }> {
  const cleaned = text.replace(/[\\%_]/g, '').trim();
  if (!cleaned) {
    const { data } = await supabase
      .from('listings')
      .select(LISTING_FIELDS)
      .eq('moderation_status', 'active')
      .order('created_at', { ascending: false })
      .limit(20);
    return { items: publicListings((data ?? []) as Record<string, unknown>[]), district_empty: false };
  }

  const { data, error } = await supabase.rpc('search_listings', {
    search_text: cleaned,
    min_price: null,
    max_price: null,
    city_filter: null,
    category_filter: null,
    sort_option: 'newest',
    limit_count: 20,
    offset_count: 0,
  });

  if (!error && Array.isArray(data) && data.length > 0) {
    return {
      items: publicListings(data as Record<string, unknown>[]),
      district_empty: false,
    };
  }

  // Запас: ilike по title, если RPC недоступен.
  const { data: fallback } = await supabase
    .from('listings')
    .select(LISTING_FIELDS)
    .eq('moderation_status', 'active')
    .or(
      `title.ilike.%${cleaned}%,description.ilike.%${cleaned}%,category_name.ilike.%${cleaned}%`,
    )
    .order('created_at', { ascending: false })
    .limit(20);
  return {
    items: (fallback ?? []) as Record<string, unknown>[],
    district_empty: false,
  };
}

async function composeChatReply(args: {
  message: string;
  prompt: string;
  ky: boolean;
  history: { role: string; content: string }[];
  provider: string;
}): Promise<string[]> {
  const fallback = [
    args.ky
      ? 'Салам! Жөн эле жазсаңыз болот. Бир нерсе керек болсо — эмне издегениңизди жазыңыз, таап берем.'
      : 'Можно просто писать. Если что-то нужно найти — напишите, что ищете, и я покажу объявления.',
  ];
  if (args.provider === 'stub') return fallback;

  const messages: LlmMessage[] = [
    {
      role: 'system',
      content: `${args.prompt || 'Ты помощник Dos Ai.'}

Человек сейчас просто общается, объявления искать не нужно.
Ответь коротко, 1–2 предложения.
Язык: ${args.ky ? 'кыргызский' : 'русский'}.
Обращайся на «вы», по-кыргызски на «сиз».
Не показывай объявления, не выдумывай цены и адреса.
Если уместно, в конце одной фразой скажи, что можно написать, что нужно найти.
Без markdown, без JSON.`,
    },
    ...args.history.map((h) => ({
      role: (h.role === 'assistant' ? 'assistant' : 'user') as 'user' | 'assistant',
      content: h.content,
    })),
    { role: 'user', content: args.message },
  ];

  try {
    const result = await complete(messages, { temperature: 0.4, json: false });
    if (result.provider === 'stub') return fallback;
    const text = result.text.trim();
    if (!text) return fallback;
    const parts = text
      .split(/\n\s*\n/)
      .map((p) => p.trim())
      .filter(Boolean)
      .slice(0, 2);
    return parts.length > 0 ? parts : fallback;
  } catch (e) {
    console.error('sabr composeChatReply failed:', e);
    return fallback;
  }
}

async function composeReply(args: {
  message: string;
  prompt: string;
  ky: boolean;
  understood: { conditions: Conditions; ask_type: boolean; provider: string };
  search: { items: Record<string, unknown>[]; district_empty: boolean };
  history: { role: string; content: string }[];
  shownListings: { id?: string; title?: string; price?: string; city?: string }[];
}): Promise<string[]> {
  const fallback = buildReply(args.understood, args.search, args.ky);
  // Заглушка и так шаблонная — второй вызов модели не нужен.
  if (args.understood.provider === 'stub') return fallback;

  const samples = args.search.items.slice(0, 5).map((row, i) => {
    const title = String(row.title ?? '').slice(0, 80);
    const price = row.price != null ? String(row.price) : '';
    const city = String(row.city ?? '').slice(0, 40);
    return `${i + 1}. ${title}${price ? ` — ${price}` : ''}${city ? ` (${city})` : ''}`;
  });

  const messages: LlmMessage[] = [
    {
      role: 'system',
      content: `${args.prompt || 'Ты помощник поиска объявлений Dos Ai.'}

Напиши короткий живой ответ (1–2 абзаца, максимум 3 коротких предложения всего).
Язык: ${args.ky ? 'кыргызский' : 'русский'}.

Правила:
1. Не выдумывай цены, адреса, телефоны, объявления — только факты из listings_sample и conditions.
2. Если found>0: упомяни 1–2 реальных заголовка/цены из sample, без выдумок.
3. Если found=0: честно скажи, что пусто, предложи перефразировать (без длинных списков).
4. ask_type=true — в конце один вопрос: квартира / комната / койка. Иначе вопросов не задавай.
5. Без markdown-кода, без JSON, без «как ИИ». Абзацы разделяй пустой строкой.
6. Отвечай с учётом всего разговора. Если человек говорит «это», «второе», «там» — имеется в виду прошлый поиск или уже показанное объявление.
7. Обращайся на «вы», не на «ты». По-кыргызски — на «сиз».`,
    },
    ...args.history.map((h) => ({
      role: (h.role === 'assistant' ? 'assistant' : 'user') as 'user' | 'assistant',
      content: h.content,
    })),
    {
      role: 'user',
      content: JSON.stringify({
        user_message: args.message,
        conditions: args.understood.conditions,
        ask_type: args.understood.ask_type,
        found: args.search.items.length,
        district_empty: args.search.district_empty,
        listings_sample: samples,
        previously_shown: shownListingsText(args.shownListings),
      }),
    },
  ];

  try {
    const result = await complete(messages, { temperature: 0.35, json: false });
    // stub / пустой провайдер — не выдаём как успех живого ответа.
    if (result.provider === 'stub') return fallback;
    const text = result.text.trim();
    if (!text) return fallback;
    const parts = text
      .split(/\n\s*\n/)
      .map((p) => p.trim())
      .filter(Boolean)
      .slice(0, 2);
    return parts.length > 0 ? parts : fallback;
  } catch (e) {
    console.error('sabr composeReply failed:', e);
    return fallback;
  }
}

function buildReply(
  understood: { conditions: Conditions; ask_type: boolean },
  search: { items: unknown[]; district_empty: boolean },
  ky: boolean,
): string[] {
  const c = understood.conditions;
  const n = search.items.length;
  const t = (ru: string, k: string) => (ky ? k : ru);

  if (
    c.topic === 'other' ||
    c.topic === 'auto' ||
    c.topic === 'services' ||
    c.topic === 'sell' ||
    c.topic === 'taxi'
  ) {
    if (n > 0) {
      return [
        t('Вот что нашлось по запросу.', 'Суроо боюнча мына булар табылды.'),
      ];
    }
    return [
      t(
        'Пока ничего не нашёл. Напишите иначе — например «работа», «такси Манас», «сатылат», «койка на Уралмаше».',
        'Азыр эч нерсе тапкан жокмун. Башкача жазыңыз — мисалы «жумуш», «такси Манас», «сатылат», «Уралмаштан койка».',
      ),
    ];
  }

  if (c.topic === 'job') {
    return [
      n > 0
        ? t('Вот свежие вакансии.', 'Мына жаңы жумуштар.')
        : t('Таких вакансий сейчас нет.', 'Мындай жумуш азыр жок.'),
    ];
  }

  const parts: string[] = [];
  if (search.district_empty && c.district) {
    parts.push(
      t(
        `В районе «${c.district}» сейчас пусто — показываю другие районы.`,
        `«${c.district}» районунда азыр жок — башка райондорду көрсөтүп жатам.`,
      ),
    );
  } else if (c.district) {
    parts.push(
      t(
        `Понял район — **${c.district}**. Вот что там есть.`,
        `Район түшүнүктүү — **${c.district}**. Ал жерде булар бар.`,
      ),
    );
  } else if (n > 0) {
    parts.push(t('Вот свежее жильё.', 'Мына жаңы турак жайлар.'));
  }

  if (n === 0) {
    parts.push(
      t(
        'По такому запросу сейчас ничего нет.',
        'Мындай суроо боюнча азыр эч нерсе жок.',
      ),
    );
  }

  if (understood.ask_type) {
    parts.push(
      t(
        'Что именно ищете — квартиру, комнату или койку?',
        'Эмне издеп жатасыз — батирби, бөлмөбү же койка-орунбу?',
      ),
    );
  } else if (c.subtype && n > 0) {
    parts.push(
      t(
        `Ок, ищу: **${c.subtype}**.`,
        `Макул, издеп жатам: **${c.subtype}**.`,
      ),
    );
  }

  return parts;
}

function buildSlots(c: Conditions, ky: boolean) {
  if (c.topic !== 'housing') return [];
  const t = (ru: string, k: string) => (ky ? k : ru);
  return [
    {
      label: t('Район', 'Район'),
      value: c.district ?? t('не указан', 'айтылган эмес'),
      missing: !c.district,
    },
    {
      label: t('Тип', 'Түрү'),
      value: c.subtype ?? t('неясен', 'белгисиз'),
      missing: !c.subtype,
    },
  ];
}

function typeChoices(ky: boolean) {
  const t = (ru: string, k: string) => (ky ? k : ru);
  return [
    {
      type: 'flat',
      title: t('Отдельная квартира', 'Өзүнчө батир'),
      subtitle: t('Студия, однушку, двушка…', 'Студия, бир же эки бөлмөлүү…'),
    },
    {
      type: 'room',
      title: t('Комната', 'Бөлмө'),
      subtitle: t('Отдельная комната в квартире', 'Батирдеги өзүнчө бөлмө'),
    },
    {
      type: 'bed',
      title: t('Койко-место', 'Койка-орун'),
      subtitle: t('С другими людьми, дешевле', 'Башкалар менен бирге, арзаныраак'),
    },
  ];
}

function foundLabel(
  search: { items: unknown[]; district_empty: boolean },
  c: Conditions,
  ky: boolean,
): string {
  const n = search.items.length;
  if (n === 0) return '';
  const t = (ru: string, k: string) => (ky ? k : ru);
  if (search.district_empty) {
    return t(`В других районах: ${n}`, `Башка райондордо: ${n}`);
  }
  if (c.topic === 'housing' && !c.subtype) {
    return t(`Всё вперемешку: ${n}`, `Баары аралаш: ${n}`);
  }
  if (c.topic && c.topic !== 'housing' && c.topic !== 'job') {
    return t(`По доске: ${n}`, `Такта боюнча: ${n}`);
  }
  return t(`Найдено: ${n}`, `Табылды: ${n}`);
}
