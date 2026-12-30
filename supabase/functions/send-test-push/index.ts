import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

import {
  corsHeaders,
  isAdminRequest,
  jsonResponse,
  sendToTokens,
} from '../_shared/fcm.ts';

/// Тестовое уведомление на ОДИН телефон. Отдельно от send-broadcast, чтобы
/// ошибка в запросе не могла разослать тест всем. В историю не пишется.
type TestPushRequest = {
  fcm_token: string;
  title: string;
  body: string;
  link_route?: string;
  image_url?: string;
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  if (!isAdminRequest(req)) {
    return jsonResponse({ error: 'Unauthorized' }, 401);
  }

  try {
    const payload = (await req.json()) as TestPushRequest;
    const token =
      typeof payload.fcm_token === 'string' ? payload.fcm_token.trim() : '';

    if (!token || !payload.title?.trim() || !payload.body?.trim()) {
      return jsonResponse(
        { error: 'fcm_token, title and body are required' },
        400,
      );
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const result = await sendToTokens(supabase, [token], {
      title: payload.title,
      body: payload.body,
      type: 'news',
      route: payload.link_route ?? '/',
      imageUrl: payload.image_url,
    });

    return jsonResponse({
      sent_count: result.sentCount,
      removed_dead_tokens: result.removedCount,
      failures: result.failures,
    });
  } catch (error) {
    return jsonResponse({ error: `${error}` }, 500);
  }
});
