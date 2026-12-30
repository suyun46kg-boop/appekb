/// Общий клиент модели для Sabr AI.
/// Порядок по умолчанию: GigaChat (Cloud.ru) → Grok → DeepSeek → заглушка.
/// Секреты (только edge/Supabase, не Flutter): CLOUDRU_API_KEY, GROK_API_KEY / XAI_API_KEY, DEEPSEEK_API_KEY.
/// Выбор: sabr_config.llm_settings или SABR_LLM=gigachat|grok|deepseek|auto|stub.
/// Модель: sabr_config.llm_settings.model или GIGACHAT_MODEL / GROK_MODEL / DEEPSEEK_MODEL.

export type LlmMessage = {
  role: 'system' | 'user' | 'assistant';
  content: string;
};

export type LlmProvider = 'stub' | 'grok' | 'deepseek' | 'gigachat';

export type LlmResult = {
  text: string;
  provider: LlmProvider;
};

export type LlmRuntimeConfig = {
  provider?: string | null;
  model?: string | null;
};

const CLOUDRU_CHAT_URL =
  'https://foundation-models.api.cloud.ru/v1/chat/completions';
const CLOUDRU_GIGACHAT_MODEL = 'GigaChat/GigaChat-4-708B-A41';

let runtimeConfig: LlmRuntimeConfig = {};

/** Подтянуть выбор из sabr_config перед complete(). */
export function setLlmRuntimeConfig(cfg: LlmRuntimeConfig | null | undefined): void {
  runtimeConfig = {
    provider: cfg?.provider?.trim() || null,
    model: cfg?.model?.trim() || null,
  };
}

function env(name: string): string {
  return Deno.env.get(name)?.trim() ?? '';
}

function cloudRuKey(): string {
  return env('CLOUDRU_API_KEY');
}

function grokKey(): string {
  return env('GROK_API_KEY') || env('XAI_API_KEY');
}

function deepseekKey(): string {
  return env('DEEPSEEK_API_KEY');
}

export function hasGigachatCreds(): boolean {
  return !!cloudRuKey();
}

export function hasGrokCreds(): boolean {
  return !!grokKey();
}

export function hasDeepseekCreds(): boolean {
  return !!deepseekKey();
}

function preferName(): string {
  return (runtimeConfig.provider || env('SABR_LLM') || 'auto').toLowerCase();
}

/** Какого провайдера возьмём первым (без учёта падения). */
export function llmProvider(): LlmProvider {
  const prefer = preferName();
  if (prefer === 'stub') return 'stub';
  if (prefer === 'gigachat' && hasGigachatCreds()) return 'gigachat';
  if (prefer === 'grok' && grokKey()) return 'grok';
  if (prefer === 'deepseek' && deepseekKey()) return 'deepseek';
  // auto / пусто: GigaChat (Cloud.ru) → Grok → DeepSeek
  if (hasGigachatCreds()) return 'gigachat';
  if (grokKey()) return 'grok';
  if (deepseekKey()) return 'deepseek';
  return 'stub';
}

function modelFor(provider: Exclude<LlmProvider, 'stub'>): string {
  if (runtimeConfig.model) return runtimeConfig.model;
  if (provider === 'gigachat') {
    return env('GIGACHAT_MODEL') || env('CLOUDRU_MODEL') || CLOUDRU_GIGACHAT_MODEL;
  }
  if (provider === 'grok') return env('GROK_MODEL') || 'grok-4.7';
  return env('DEEPSEEK_MODEL') || 'deepseek-chat';
}

/** JSON из ответа модели: обрезает ```json ... ``` если модель их добавила. */
export function extractJson(text: string): unknown {
  const trimmed = text.trim();
  const fenced = trimmed.match(/```(?:json)?\s*([\s\S]*?)```/i);
  const raw = (fenced?.[1] ?? trimmed).trim();
  const start = raw.indexOf('{');
  const startArr = raw.indexOf('[');
  let slice = raw;
  if (startArr >= 0 && (start < 0 || startArr < start)) {
    slice = raw.slice(startArr, raw.lastIndexOf(']') + 1);
  } else if (start >= 0) {
    slice = raw.slice(start, raw.lastIndexOf('}') + 1);
  }
  return JSON.parse(slice);
}

export async function complete(
  messages: LlmMessage[],
  opts: { temperature?: number; json?: boolean } = {},
): Promise<LlmResult> {
  const order = providerOrder();
  const errors: string[] = [];

  for (const provider of order) {
    if (provider === 'stub') {
      return { text: stubComplete(messages), provider: 'stub' };
    }
    try {
      if (provider === 'gigachat') {
        // Как в официальном примере Cloud.ru OpenAI SDK.
        return await callOpenAiCompatible({
          provider: 'gigachat',
          url: CLOUDRU_CHAT_URL,
          key: cloudRuKey(),
          model: modelFor('gigachat'),
          messages,
          opts,
          jsonMode: 'hint',
          maxTokens: 2500,
          topP: 0.95,
          presencePenalty: 0,
          extraBody: { provider: { sort: 'price' } },
        });
      }
      if (provider === 'grok') {
        return await callOpenAiCompatible({
          provider: 'grok',
          url: 'https://api.x.ai/v1/chat/completions',
          key: grokKey(),
          model: modelFor('grok'),
          messages,
          opts,
        });
      }
      return await callOpenAiCompatible({
        provider: 'deepseek',
        url: 'https://api.deepseek.com/chat/completions',
        key: deepseekKey(),
        model: modelFor('deepseek'),
        messages,
        opts,
      });
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      console.error(`sabr llm ${provider} failed:`, msg);
      errors.push(`${provider}: ${msg}`);
    }
  }

  if (errors.length > 0) {
    console.error('sabr llm fallback to stub after:', errors.join(' | '));
  }
  return { text: stubComplete(messages), provider: 'stub' };
}

function providerOrder(): LlmProvider[] {
  const first = llmProvider();
  if (first === 'stub') return ['stub'];

  const rest: LlmProvider[] = [];
  if (first !== 'gigachat' && hasGigachatCreds()) rest.push('gigachat');
  if (first !== 'grok' && grokKey()) rest.push('grok');
  if (first !== 'deepseek' && deepseekKey()) rest.push('deepseek');
  return [first, ...rest, 'stub'];
}

async function callOpenAiCompatible(args: {
  provider: 'gigachat' | 'grok' | 'deepseek';
  url: string;
  key: string;
  model: string;
  messages: LlmMessage[];
  opts: { temperature?: number; json?: boolean };
  /** По умолчанию response_format; hint — только текстовая просьба JSON. */
  jsonMode?: 'response_format' | 'hint';
  maxTokens?: number;
  topP?: number;
  presencePenalty?: number;
  extraBody?: Record<string, unknown>;
}): Promise<LlmResult> {
  if (!args.key) throw new Error(`${args.provider}: no api key`);

  const jsonMode = args.jsonMode ?? 'response_format';
  const messages = args.opts.json && jsonMode === 'hint'
    ? injectJsonHint(args.messages)
    : args.messages;

  const body: Record<string, unknown> = {
    model: args.model,
    messages,
    temperature: args.opts.temperature ?? 0.2,
    ...(args.maxTokens != null ? { max_tokens: args.maxTokens } : {}),
    ...(args.topP != null ? { top_p: args.topP } : {}),
    ...(args.presencePenalty != null
      ? { presence_penalty: args.presencePenalty }
      : {}),
    ...(args.extraBody ?? {}),
  };
  if (args.opts.json && jsonMode === 'response_format') {
    body.response_format = { type: 'json_object' };
  }

  const res = await fetch(args.url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${args.key}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`${args.provider} ${res.status}: ${text.slice(0, 400)}`);
  }
  const data = await res.json();
  const text = data?.choices?.[0]?.message?.content;
  if (typeof text !== 'string' || !text.trim()) {
    throw new Error(`${args.provider}: empty content`);
  }
  return { text, provider: args.provider };
}

function injectJsonHint(messages: LlmMessage[]): LlmMessage[] {
  const hint =
    'Ответь только валидным JSON-объектом без markdown и без пояснений.';
  if (messages.length === 0) {
    return [{ role: 'system', content: hint }];
  }
  const [first, ...rest] = messages;
  if (first.role === 'system') {
    return [{ ...first, content: `${first.content}\n\n${hint}` }, ...rest];
  }
  return [{ role: 'system', content: hint }, ...messages];
}

// ---------------------------------------------------------------------------
// Заглушка: те же правила, что на телефоне, пока ключа нет.
// ---------------------------------------------------------------------------

function stubComplete(messages: LlmMessage[]): string {
  const lastUser = [...messages].reverse().find((m) => m.role === 'user');
  const text = lastUser?.content ?? '';
  const system = messages.find((m) => m.role === 'system')?.content ?? '';

  if (system.includes('разбираешь объявления') || text.includes('"title"')) {
    return JSON.stringify(stubParseListing(text));
  }
  return JSON.stringify(stubChat(text, system));
}

function norm(s: string): string {
  return s
    .toLowerCase()
    .replace(/ё/g, 'е')
    .replace(/\s+/g, ' ')
    .trim();
}

function stubParseListing(raw: string): Record<string, unknown> {
  let title = '';
  let description = '';
  try {
    const obj = JSON.parse(raw) as { title?: string; description?: string };
    title = obj.title ?? '';
    description = obj.description ?? '';
  } catch {
    title = raw;
  }
  const t = norm(`${title} ${description}`);

  const seek =
    /\b(ищу|ищем|нужна|нужен|нужно|керек|издеп)\b/.test(t) &&
    !/\b(сдам|сдаю|сдаётся|сдается|берилет|алабыз|подселим|шерик)\b/.test(t);

  let subtype: string = 'unrecognized';
  if (
    /(койк|хостел|орун|бир бала|бир кыз|шерик|подселен|место в комнат)/.test(t)
  ) {
    subtype = 'bed';
  } else if (/(комнат(?!н)|бөлм)/.test(t) && !/(квартир|батир)/.test(t)) {
    subtype = 'room';
  } else if (/(студи)/.test(t)) {
    subtype = 'studio';
  } else if (/(квартир|батир|однушк|двушк|1-?к|2-?к)/.test(t)) {
    subtype = 'flat';
  }

  if (/(алабыз|шерик|подселим|берём одного|берем одного)/.test(t)) {
    subtype = 'bed';
  }

  let forWhom: string = 'unspecified';
  if (/(девушк|женщин|кыз|кызга)/.test(t)) forWhom = 'female';
  else if (/(парн|мужчин|эркек|бала(?!га))/.test(t)) forWhom = 'male';
  else if (/(семь|семье|үй-бүл)/.test(t)) forWhom = 'family';

  const district = stubDistrict(t);

  return {
    subtype,
    offer_or_seek: seek ? 'seek' : 'offer',
    for_whom: forWhom,
    district,
    confidence: subtype === 'unrecognized' ? 'low' : 'high',
    note: 'stub',
  };
}

function stubDistrict(t: string): string | null {
  const list: [string, RegExp][] = [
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
  for (const [id, re] of list) {
    if (re.test(t)) return id;
  }
  return null;
}

function stubChat(userText: string, _system: string): Record<string, unknown> {
  const t = norm(userText);
  const housing =
    /(квартир|комнат|койк|жиль|батир|бөлм|орун|студи|однушк)/.test(t);
  const job = /(работ|вакан|жумуш|подработ)/.test(t);

  let topic: 'housing' | 'job' | 'other' = 'other';
  if (job && !housing) topic = 'job';
  else if (housing) topic = 'housing';

  let subtype: string | null = null;
  if (/(койк|хостел|орун)/.test(t)) subtype = 'bed';
  else if (/(комнат|бөлм)/.test(t) && !/(квартир|батир)/.test(t)) {
    subtype = 'room';
  } else if (/(студи|однушк|двушк|отдельн)/.test(t)) subtype = 'flat';

  const district = stubDistrict(t);
  let forWhom: string | null = null;
  if (/(девушк|кыз)/.test(t)) forWhom = 'female';
  else if (/(парн|эркек)/.test(t)) forWhom = 'male';

  return {
    topic,
    subtype,
    district,
    for_whom: forWhom,
    offer_or_seek: topic === 'housing' ? 'offer' : null,
    ask_type: topic === 'housing' && !subtype,
    reply_hint: null,
  };
}
