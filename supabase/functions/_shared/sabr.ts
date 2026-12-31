import { createClient, type SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

import { corsHeaders, jsonResponse } from './fcm.ts';
import {
  complete,
  extractJson,
  llmProvider,
  setLlmRuntimeConfig,
  type LlmMessage,
  type LlmProvider,
  type LlmRuntimeConfig,
} from './llm.ts';

export { corsHeaders, jsonResponse, llmProvider, setLlmRuntimeConfig };

export function supabaseAdmin(): SupabaseClient {
  return createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  );
}

export async function loadPrompt(
  supabase: SupabaseClient,
  key: string,
): Promise<string> {
  const { data } = await supabase
    .from('sabr_config')
    .select('value')
    .eq('key', key)
    .maybeSingle();
  const value = data?.value as { ru?: string } | string | null;
  if (!value) return '';
  if (typeof value === 'string') return value;
  return value.ru ?? '';
}

/** Выбор модели из админки (sabr_config.llm_settings). */
export async function loadLlmSettings(
  supabase: SupabaseClient,
): Promise<LlmRuntimeConfig> {
  const { data } = await supabase
    .from('sabr_config')
    .select('value')
    .eq('key', 'llm_settings')
    .maybeSingle();
  const value = (data?.value ?? {}) as Record<string, unknown>;
  const provider = typeof value.provider === 'string' ? value.provider : null;
  const model = typeof value.model === 'string' ? value.model : null;
  const cfg = { provider, model };
  setLlmRuntimeConfig(cfg);
  return cfg;
}

const SUBTYPES = new Set(['bed', 'room', 'flat', 'studio', 'unrecognized']);
const OFFER = new Set(['offer', 'seek', 'unclear']);
const WHOM = new Set(['male', 'female', 'family', 'any', 'unspecified']);
const CONF = new Set(['high', 'low']);
const TOPICS = new Set([
  'housing',
  'job',
  'taxi',
  'auto',
  'services',
  'sell',
  'other',
]);

export type ParsedListing = {
  topic: string;
  subtype: string | null;
  offer_or_seek: string | null;
  for_whom: string | null;
  district: string | null;
  confidence: string;
};

export function sanitizeParsed(raw: unknown, districtIds: Set<string>): ParsedListing {
  const o = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const topic = typeof o.topic === 'string' && TOPICS.has(o.topic)
    ? o.topic
    : 'other';
  let subtype = typeof o.subtype === 'string' && SUBTYPES.has(o.subtype)
    ? o.subtype
    : 'unrecognized';
  // subtype имеет смысл только для жилья
  if (topic !== 'housing') subtype = 'unrecognized';
  const offer = typeof o.offer_or_seek === 'string' && OFFER.has(o.offer_or_seek)
    ? o.offer_or_seek
    : 'unclear';
  const whom = typeof o.for_whom === 'string' && WHOM.has(o.for_whom)
    ? o.for_whom
    : 'unspecified';
  const district = typeof o.district === 'string' && districtIds.has(o.district)
    ? o.district
    : null;
  const confidence = typeof o.confidence === 'string' && CONF.has(o.confidence)
    ? o.confidence
    : topic === 'other' || (topic === 'housing' && subtype === 'unrecognized')
    ? 'low'
    : 'high';
  return {
    topic,
    subtype,
    offer_or_seek: offer,
    for_whom: whom,
    district,
    confidence,
  };
}

export async function districtIdSet(supabase: SupabaseClient): Promise<Set<string>> {
  const { data } = await supabase.from('sabr_districts').select('id');
  return new Set((data ?? []).map((r) => r.id as string));
}

export type DistrictNames = Map<string, { ru: string; ky: string }>;

export async function loadDistricts(supabase: SupabaseClient): Promise<DistrictNames> {
  const { data } = await supabase.from('sabr_districts').select('id, name_ru, name_ky');
  return new Map(
    (data ?? []).map((r) => [
      r.id as string,
      { ru: r.name_ru as string, ky: (r.name_ky || r.name_ru) as string },
    ]),
  );
}

export async function parseListingText(
  title: string,
  description: string,
  systemPrompt: string,
  categoryName?: string | null,
): Promise<{ provider: LlmProvider; raw: string }> {
  const messages: LlmMessage[] = [
    {
      role: 'system',
      content: `${systemPrompt}

Разметь объявление доски (любая категория). Верни только JSON:
{
  "topic": "housing|job|taxi|auto|services|sell|other",
  "subtype": "bed|room|flat|studio|unrecognized",
  "offer_or_seek": "offer|seek|unclear",
  "for_whom": "male|female|family|any|unspecified",
  "district": "id района или null",
  "confidence": "high|low"
}

Правила:
1. topic по смыслу: жильё; работа/жумуш/халтура; такси/граница/Манас; авто; услуги; сатылат/продажа; иначе other.
2. subtype заполняй только для housing, иначе unrecognized.
3. Цену не трогай. Ничего не выдумывай.
4. «бир бала алабыз», «шерик» → housing + bed + offer.
5. «квартира керек» → housing + seek. «берилет»/«сдаётся» → offer.
6. Категория объявления — подсказка, но текст важнее.
7. Район — только если явно есть в тексте.`,
    },
    {
      role: 'user',
      content: JSON.stringify({
        title,
        description: description.slice(0, 2000),
        category_name: categoryName ?? null,
      }),
    },
  ];

  const result = await complete(messages, { json: true, temperature: 0.1 });
  return { provider: result.provider, raw: result.text };
}

/** Разбор с проверкой по справочнику районов. */
export async function parseAndSanitize(
  supabase: SupabaseClient,
  title: string,
  description: string,
  systemPrompt: string,
  categoryName?: string | null,
): Promise<{ parsed: ParsedListing; provider: LlmProvider }> {
  const districts = await districtIdSet(supabase);
  const { raw, provider } = await parseListingText(
    title,
    description,
    systemPrompt,
    categoryName,
  );
  let obj: unknown;
  try {
    obj = extractJson(raw);
  } catch {
    obj = {};
  }
  return { parsed: sanitizeParsed(obj, districts), provider };
}

export async function applyParseToListing(
  supabase: SupabaseClient,
  listingId: string,
): Promise<{ ok: boolean; reason?: string; provider?: string; parsed?: ParsedListing }> {
  const { data: listing, error } = await supabase
    .from('listings')
    .select('id, title, description, ai_manual, category_id, category_name')
    .eq('id', listingId)
    .maybeSingle();
  if (error) throw error;
  if (!listing) return { ok: false, reason: 'not_found' };
  if (listing.ai_manual) return { ok: false, reason: 'manual' };

  const prompt = await loadPrompt(supabase, 'parse_prompt');
  const { parsed, provider } = await parseAndSanitize(
    supabase,
    listing.title ?? '',
    listing.description ?? '',
    prompt || 'Ты разбираешь объявления доски.',
    listing.category_name ?? null,
  );

  const { error: updError } = await supabase
    .from('listings')
    .update({
      ai_topic: parsed.topic,
      ai_subtype: parsed.subtype,
      ai_offer_or_seek: parsed.offer_or_seek,
      ai_for_whom: parsed.for_whom,
      ai_district: parsed.district,
      ai_confidence: parsed.confidence,
      ai_processed_at: new Date().toISOString(),
    })
    .eq('id', listingId)
    .eq('ai_manual', false);
  if (updError) throw updError;

  return { ok: true, provider, parsed };
}
