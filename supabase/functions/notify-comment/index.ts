import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

import {
  corsHeaders,
  isAdminRequest,
  jsonResponse,
  sendToTokens,
} from '../_shared/fcm.ts';

/// Called by the `listing_comments` insert trigger (supabase/listing_comments.sql).
/// Pushes the new comment to the seller and, for a reply, to the author of the
/// comment being answered. The commenter never gets their own push.
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (!isAdminRequest(req)) {
    return jsonResponse({ error: 'Unauthorized' }, 401);
  }

  try {
    const { comment_id: commentId } = await req.json();
    if (!commentId) {
      return jsonResponse({ error: 'comment_id is required' }, 400);
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    const { data: comment, error } = await supabase
      .from('listing_comments')
      .select('id, listing_id, user_id, user_name, text, reply_to, is_hidden')
      .eq('id', commentId)
      .maybeSingle();
    if (error) throw error;
    if (!comment || comment.is_hidden) {
      return jsonResponse({ sent_count: 0, reason: 'comment missing' });
    }

    const { data: listing } = await supabase
      .from('listings')
      .select('id, title, img, user_id, moderation_status')
      .eq('id', comment.listing_id)
      .maybeSingle();
    if (!listing || (listing.moderation_status && listing.moderation_status !== 'active')) {
      return jsonResponse({ sent_count: 0, reason: 'listing not active' });
    }

    let repliedTo: string | null = null;
    if (comment.reply_to) {
      const { data: parent } = await supabase
        .from('listing_comments')
        .select('user_id')
        .eq('id', comment.reply_to)
        .maybeSingle();
      repliedTo = parent?.user_id ?? null;
    }

    const author = `${comment.user_id}`;
    const seller = listing.user_id ? `${listing.user_id}` : null;
    const fromSeller = author === seller;
    const name = (comment.user_name ?? '').trim() || 'Пользователь';
    const title = `${listing.title ?? ''}`.trim();
    const text = `${comment.text ?? ''}`.trim();
    const shortText = text.length > 120 ? `${text.slice(0, 117)}…` : text;
    const route = `/pagpage?idproductpage=${listing.id}`;
    const imageUrl = listing.img?.startsWith('http') ? listing.img : undefined;

    // Получатель → текст. Продавцу, которому ответили, хватает одного пуша.
    const messages = new Map<string, { title: string; body: string }>();
    if (repliedTo && repliedTo !== author) {
      messages.set(`${repliedTo}`, {
        title: fromSeller ? 'Продавец ответил вам' : `${name} ответил(а) вам`,
        body: title ? `«${title}»: ${shortText}` : shortText,
      });
    }
    if (seller && !fromSeller && !messages.has(seller)) {
      messages.set(seller, {
        title: title ? `Новый комментарий: «${title}»` : 'Новый комментарий',
        body: `${name}: ${shortText}`,
      });
    }

    let sent = 0;
    for (const [userId, message] of messages) {
      const { data: rows, error: tokensError } = await supabase
        .from('device_tokens')
        .select('fcm_token')
        .eq('user_id', userId);
      if (tokensError) throw tokensError;
      const tokens = (rows ?? []).map((row) => row.fcm_token as string);
      const result = await sendToTokens(supabase, tokens, {
        ...message,
        type: 'comment',
        route,
        imageUrl,
      });
      sent += result.sentCount;
    }

    return jsonResponse({ sent_count: sent, recipients: messages.size });
  } catch (error) {
    return jsonResponse({ error: `${error}` }, 500);
  }
});
