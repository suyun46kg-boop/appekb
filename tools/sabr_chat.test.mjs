/** Dos Ai на сервере без сети: node --test tools/sabr_chat.test.mjs */
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import { mock, test } from 'node:test';

const DAY = 86_400_000;
const ago = (days) => new Date(Date.now() - days * DAY).toISOString();

let env = {};
let rows = [];
let handler;
let calls = [];
let llm = () => ({});

// --- подмена базы -----------------------------------------------------------
function query(table) {
  const filters = [];
  const result = () => {
    if (table === 'sabr_districts') {
      return { data: [{ id: 'uralmash', name_ru: 'Уралмаш', name_ky: 'Уралмаш' }] };
    }
    if (table === 'listings') return { data: rows.filter((r) => filters.every((f) => f(r))) };
    return { data: null };
  };
  const q = {
    select: () => q, order: () => q, limit: () => q, or: () => q,
    insert: async () => ({}),
    maybeSingle: async () => ({ data: q.key === 'llm_settings' ? { value: env.settings } : null }),
    eq: (col, value) => {
      if (col === 'key') q.key = value;
      else if (col === 'ai_topic') filters.push((r) => r.ai_topic === value);
      return q;
    },
    in: (_col, ids) => { filters.push((r) => ids.includes(r.category_id)); return q; },
    then: (ok, no) => Promise.resolve(result()).then(ok, no),
  };
  return q;
}
globalThis.__supabase = {
  from: query,
  rpc: async (name, args) => {
    if (name !== 'search_listings') return { data: [] };
    const words = args.search_text.toLowerCase().split(/\s+/);
    return { data: rows.filter((r) => words.some((w) => `${r.title} ${r.description}`.toLowerCase().includes(w))) };
  },
};
registerHooks({
  resolve(spec, ctx, next) {
    if (spec.startsWith('https://')) {
      return { url: 'data:text/javascript,export const createClient=()=>globalThis.__supabase', shortCircuit: true };
    }
    return next(spec, ctx);
  },
});
globalThis.Deno = { env: { get: (k) => env[k] }, serve: (h) => { handler = h; } };

// --- подмена моделей ----------------------------------------------------------
globalThis.fetch = (url, init) => {
  const provider = url.includes('x.ai') ? 'grok' : 'gigachat';
  const body = JSON.parse(init.body);
  calls.push({ provider, model: body.model, messages: body.messages });
  return new Promise((resolve, reject) => {
    init.signal.addEventListener('abort', () => reject(new Error('aborted')));
    const answer = llm(provider, body.messages);
    if (answer === 'hang') return;
    if (answer === 'down') return resolve(new Response('busy', { status: 503 }));
    const content = typeof answer === 'string' ? answer : JSON.stringify(answer);
    resolve(Response.json({ choices: [{ message: { content } }] }));
  });
};

await import('../supabase/functions/sabr-chat/index.ts');
const { complete, setLlmRuntimeConfig } = await import('../supabase/functions/_shared/llm.ts');
const rules = await import('../supabase/functions/_shared/sabr_rules.ts');

const picking = (messages) => messages[0].content.includes('"keep"');
const listings = (messages) => JSON.parse(messages.at(-1).content).listings;

async function chat(message, extra = {}) {
  calls = [];
  const res = await handler(new Request('http://x', {
    method: 'POST', body: JSON.stringify({ message, locale: 'ru', ...extra }),
  }));
  assert.equal(res.status, 200);
  return res.json();
}
function setup(options = {}) {
  env = { CLOUDRU_API_KEY: 'a', XAI_API_KEY: 'b', settings: { provider: 'auto', model: null }, ...options };
  setLlmRuntimeConfig(env.settings);
}
const row = (id, title, extra = {}) => ({
  id, title, description: '', price: null, created_at: ago(1), moderation_status: 'active', ...extra,
});
const keepAll = (understood, reply = 'Вот.') => (_p, m) =>
  picking(m) ? { keep: listings(m).map((_, i) => i + 1), reply } : understood;

// --- чат ------------------------------------------------------------------------
test('поиск — два вызова модели, цена в рублях даже если модель пишет «сом»', async () => {
  setup();
  rows = [row('1', 'Бөлмө берилет', { price: 16000, category_id: 301, description: 'Уралмаш' })];
  llm = keepAll({ intent: 'search', topic: 'housing', subtype: 'room', district: 'uralmash' }, 'Бөлмө бар — 16 000 сом.');
  const r = await chat('Уралмаштан бөлмө керек', { locale: 'ky' });
  assert.equal(calls.length, 2);
  assert.deepEqual(r.paragraphs, ['Бөлмө бар — 16 000 ₽.']);
  assert.equal(r.listings.length, 1);
  assert.equal(r.district_empty, false);
  assert.match(listings(calls[1].messages)[0], /16 000 ₽/);
});

test('разговор — один вызов', async () => {
  setup();
  llm = () => ({ intent: 'chat', topic: 'other', reply: 'Здравствуйте!' });
  const r = await chat('привет');
  assert.equal(calls.length, 1);
  assert.equal(r.intent, 'chat');
  assert.deepEqual(r.paragraphs, ['Здравствуйте!']);
});

test('чужой район не выдаётся за нужный', async () => {
  setup();
  rows = [row('1', 'Комната', { category_id: 301, description: 'Бебеля 164' })];
  llm = keepAll({ intent: 'search', topic: 'housing', subtype: 'room', district: 'uralmash' });
  const r = await chat('комната на Уралмаше');
  assert.equal(r.district_empty, true);
  const asked = JSON.parse(calls[1].messages.at(-1).content);
  assert.equal(asked.district_empty, true);
  assert.equal(asked.district, 'Уралмаш');
});

test('одно объявление в районе не теряется среди чужих', async () => {
  setup();
  rows = [row('ural', 'Комната', { category_id: 301, description: 'Уралмаш' }),
    ...['a', 'b', 'c'].map((id) => row(id, 'Комната', { category_id: 301, description: 'Ботаника' }))];
  llm = keepAll({ intent: 'search', topic: 'housing', subtype: 'room', district: 'uralmash' });
  const r = await chat('комната на Уралмаше');
  assert.deepEqual(r.listings.map((x) => x.id), ['ural']);
});

test('мастера отдельно от тех, кто ищет мастера', async () => {
  setup();
  rows = [row('master', 'Сантехник', { category_id: 4, ai_topic: 'services', ai_offer_or_seek: 'offer' }),
    row('client', 'Сантехник керек', { category_id: 4, ai_topic: 'services', ai_offer_or_seek: 'seek' })];
  llm = keepAll({ intent: 'search', topic: 'services', search_text: 'сантехник' });
  assert.deepEqual((await chat('нужен сантехник')).listings.map((x) => x.id), ['master']);
  assert.deepEqual((await chat('я сантехник, предлагаю услуги')).listings.map((x) => x.id), ['client']);
});

test('прошедших поездок нет, пустой ответ не тратит второй вызов', async () => {
  setup();
  rows = [row('old', 'Екатеринбург Бишкек', { category_id: 1401, ai_topic: 'taxi', description: 'жолго чыгабыз', created_at: ago(27) })];
  llm = keepAll({ intent: 'search', topic: 'taxi', search_text: 'такси бишкек' });
  const r = await chat('такси до Бишкека');
  assert.equal(r.listings.length, 0);
  assert.equal(calls.length, 1);
  assert.match(r.paragraphs[0], /поездок/);
});

test('обе модели упали — ищем по правилам, а не «не работает»', async () => {
  setup();
  rows = [row('1', 'Комната', { category_id: 301, description: 'Уралмаш' })];
  llm = () => 'down';
  const r = await chat('комната на Уралмаше');
  assert.equal(r.provider, 'rules');
  assert.deepEqual(r.listings.map((x) => x.id), ['1']);
  assert.doesNotMatch(r.paragraphs.join(' '), /uralmash|room/);
});

test('помощник выключен в админке — остаётся stub', async () => {
  setup({ settings: { provider: 'stub', model: null } });
  rows = [];
  assert.equal((await chat('комната')).provider, 'stub');
  assert.equal(calls.length, 0);
});

test('сбой на втором шаге — карточки всё равно есть', async () => {
  setup();
  rows = [row('1', 'Комната', { category_id: 301 })];
  llm = (_p, m) => (picking(m) ? 'down' : { intent: 'search', topic: 'housing', subtype: 'room' });
  const r = await chat('нужна комната');
  assert.equal(r.provider, 'gigachat');
  assert.equal(r.listings.length, 1);
});

// --- клиент модели ----------------------------------------------------------------
const hello = [{ role: 'user', content: 'x' }];

test('модель из админки не уходит чужому провайдеру', async () => {
  setup({ settings: { provider: 'gigachat', model: 'GigaChat/Custom' } });
  calls = [];
  llm = (p) => (p === 'gigachat' ? 'down' : 'ok');
  assert.equal((await complete(hello)).provider, 'grok');
  assert.deepEqual(calls.map((c) => c.model), ['GigaChat/Custom', 'grok-4.7']);
});

test('битый JSON — отвечает запасная', async () => {
  setup();
  llm = (p) => (p === 'gigachat' ? 'не json' : { a: 1 });
  assert.equal((await complete(hello, { json: true })).provider, 'grok');
});

test('молчит 5 секунд — подключается запасная; молчат обе — есть предел', async () => {
  setup();
  mock.timers.enable({ apis: ['setTimeout'] });
  try {
    calls = [];
    llm = (p) => (p === 'gigachat' ? 'hang' : 'ok');
    const hedged = complete(hello);
    mock.timers.tick(4_900);
    assert.equal(calls.length, 1);
    mock.timers.tick(200);
    assert.equal((await hedged).provider, 'grok');

    llm = () => 'hang';
    const dead = complete(hello);
    mock.timers.tick(5_000);
    mock.timers.tick(19_000);
    assert.equal((await dead).provider, 'stub');
  } finally {
    mock.timers.reset();
  }
});

// --- правила --------------------------------------------------------------------------
test('даты поездок', () => {
  const now = Date.parse('2026-12-31T10:00:00Z');
  const past = (created, title, description = '') =>
    rules.isPastTrip({ title, description, created_at: created, ai_topic: 'taxi' }, now);
  assert.equal(past('2026-12-20T10:00:00', 'Екб Бишкек 20/21'), true);
  assert.equal(past('2026-12-30T10:00:00', 'Екб Бишкек 5 январь'), false);
  assert.equal(past('2026-12-30T10:00:00', 'Екб Ош 2, 3 январь', '3 орун бар'), false);
  assert.equal(past('2026-12-30T10:00:00', 'Екб Ош 30/31'), false);
  assert.equal(past('2026-12-30T10:00:00', 'Екб Ош 30-31 декабрь'), false);
  assert.equal(past('2026-12-02T10:00:00', 'Екб Ош 02.01.2027'), false);
  assert.equal(past('2026-12-28T10:00:00', 'Бүгүн жолго чыгабыз'), true);
  assert.equal(past('2026-11-26T10:00:00', 'Границага такси кунуно'), false);
  assert.equal(rules.isPastTrip({ title: 'Комната с 5 декабря', category_id: 301, created_at: '2026-12-01' }, now), false);
});

test('валюта и районы', () => {
  assert.equal(rules.priceText(16000), '16 000 ₽');
  assert.equal(rules.priceText(0), '');
  assert.equal(rules.fixCurrency('16 миң сомго, 900 сом.', ['Комната']), '16 миң ₽, 900 ₽.');
  assert.equal(rules.fixCurrency('70 000 сом', ['Сомду рубльга алмаштырам']), '70 000 сом');
  assert.equal(rules.isInDistrict({ title: 'Койка ВИЗ' }, 'viz'), true);
  assert.equal(rules.isInDistrict({ title: 'Помощь с визой' }, 'viz'), false);
  assert.equal(rules.isInDistrict({ title: 'Автовокзал' }, 'vokzal'), false);
  assert.equal(rules.isInDistrict({ title: 'у торгового центра' }, 'center'), false);
});

test('работа с жильём находится и среди старых вакансий', async () => {
  setup();
  rows = [
    ...Array.from({ length: 30 }, (_, i) => row(`new${i}`, 'Нужен грузчик', { category_id: 201 })),
    row('no', 'Дворник', { category_id: 201, description: 'без жилья', created_at: ago(20) }),
    row('yes', 'Разнорабочий', { category_id: 201, description: 'Проживание бесплатно', created_at: ago(25) }),
  ];
  llm = keepAll({ intent: 'search', topic: 'job' });
  assert.deepEqual((await chat('Работа с жильём')).listings.map((x) => x.id), ['yes']);
  assert.deepEqual(
    (await chat('Турак жайы менен жумуш', { locale: 'ky' })).listings.map((x) => x.id), ['yes']);
  // Обычный запрос работает как раньше.
  assert.equal((await chat('Нужна работа')).listings.length, 8);
});
