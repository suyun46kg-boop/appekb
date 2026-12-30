/// Старая функция разметки. Dos Ai её больше не вызывает:
/// метки объявлений пишет другой агент.
/// Вызов: { listing_id } или { limit: 50 } для пачки ещё не обработанных.
/// Авторизация: service_role Bearer или x-admin-key.

import { isAdminRequest } from '../_shared/fcm.ts';
import {
  applyParseToListing,
  corsHeaders,
  jsonResponse,
  llmProvider,
  loadLlmSettings,
  supabaseAdmin,
} from '../_shared/sabr.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  const auth = req.headers.get('Authorization') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const asService = !!serviceKey && auth === `Bearer ${serviceKey}`;
  if (!asService && !isAdminRequest(req)) {
    return jsonResponse({ error: 'Unauthorized' }, 401);
  }

  try {
    const body = await req.json().catch(() => ({})) as {
      listing_id?: string;
      limit?: number;
    };
    const supabase = supabaseAdmin();
    await loadLlmSettings(supabase);
    const provider = llmProvider();

    if (body.listing_id) {
      const result = await applyParseToListing(supabase, body.listing_id);
      return jsonResponse({ ...result, provider: result.provider ?? provider });
    }

    // До 100 за вызов; все категории (без фильтра category_id).
    const limit = Math.min(Math.max(body.limit ?? 30, 1), 100);
    const { data: rows, error } = await supabase
      .from('listings')
      .select('id')
      .eq('ai_manual', false)
      .is('ai_processed_at', null)
      .order('created_at', { ascending: false })
      .limit(limit);
    if (error) throw error;

    const results = [];
    for (const row of rows ?? []) {
      results.push(await applyParseToListing(supabase, row.id as string));
    }
    return jsonResponse({
      provider,
      processed: results.filter((r) => r.ok).length,
      skipped: results.filter((r) => !r.ok).length,
      results,
    });
  } catch (e) {
    console.error('sabr-parse failed', e);
    return jsonResponse(
      { error: e instanceof Error ? e.message : 'parse failed' },
      500,
    );
  }
});
