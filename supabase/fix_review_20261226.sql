-- Патч после разбора ошибок. Запускать в SQL Editor после уже применённых
-- moderation_setup.sql, push_notifications_anonymous.sql, category_interests.sql,
-- listing_boost.sql, sabr_ai.sql / sabr_ai_topic.sql, delete_account.sql.
-- Можно выполнять повторно.

BEGIN;

-- 1. Гостевая жалоба сохраняет стабильный anon_ id с телефона.
--    Иначе уникальный индекс (listing_id, reporter_id) не срабатывает.
CREATE OR REPLACE FUNCTION public.protect_listing_report_identity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM 1 FROM public.listings
  WHERE id::text = CASE WHEN TG_OP = 'INSERT' THEN NEW.listing_id ELSE OLD.listing_id END
  FOR UPDATE;

  IF TG_OP = 'INSERT' THEN
    IF auth.role() = 'authenticated' THEN
      NEW.reporter_id := auth.uid()::text;
    ELSIF auth.role() = 'anon' THEN
      IF NEW.reporter_id IS NULL OR NEW.reporter_id !~ '^anon_[A-Za-z0-9_]+$' THEN
        NEW.reporter_id := 'anon_' || gen_random_uuid()::text;
      END IF;
    END IF;
    IF auth.role() IN ('anon', 'authenticated') THEN
      NEW.created_at := clock_timestamp();
    END IF;
  ELSIF auth.role() IN ('anon', 'authenticated') THEN
    NEW.listing_id := OLD.listing_id;
    NEW.reporter_id := OLD.reporter_id;
    NEW.created_at := OLD.created_at;
  END IF;
  RETURN NEW;
END;
$$;

-- 2. Вошедший пользователь видит и меняет только свои пуш-токены.
--    Гостевую строку можно привязать к себе при upsert по известному fcm_token,
--    но SELECT чужих гостевых токенов закрыт.
DROP POLICY IF EXISTS "device_tokens_select_auth" ON public.device_tokens;
CREATE POLICY "device_tokens_select_auth"
  ON public.device_tokens
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "device_tokens_update_auth" ON public.device_tokens;
CREATE POLICY "device_tokens_update_auth"
  ON public.device_tokens
  FOR UPDATE
  TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id)
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

DROP POLICY IF EXISTS "device_tokens_insert_auth" ON public.device_tokens;
CREATE POLICY "device_tokens_insert_auth"
  ON public.device_tokens
  FOR INSERT
  TO authenticated
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

-- 3. Интересы категорий: вошедший пишет только свои или гостевые строки
--    своего устройства (upsert по fcm_token). Чужие user_id закрыты.
DROP POLICY IF EXISTS "category_interests_insert_auth" ON public.category_interests;
CREATE POLICY "category_interests_insert_auth"
  ON public.category_interests
  FOR INSERT
  TO authenticated
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

DROP POLICY IF EXISTS "category_interests_update_auth" ON public.category_interests;
CREATE POLICY "category_interests_update_auth"
  ON public.category_interests
  FOR UPDATE
  TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id)
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

DROP POLICY IF EXISTS "category_interests_delete_auth" ON public.category_interests;
CREATE POLICY "category_interests_delete_auth"
  ON public.category_interests
  FOR DELETE
  TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id);

-- 4. Владелец не двигает created_at и не правит AI-разметку / пароль.
CREATE OR REPLACE FUNCTION public.protect_listing_owner_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF auth.role() IN ('anon', 'authenticated') THEN
    IF TG_OP = 'INSERT' THEN
      NEW.created_at := now();
    ELSE
      NEW.created_at := OLD.created_at;
    END IF;
    IF TG_OP = 'UPDATE' THEN
      NEW.ai_manual := OLD.ai_manual;
      NEW.ai_subtype := OLD.ai_subtype;
      NEW.ai_district := OLD.ai_district;
      NEW.ai_for_whom := OLD.ai_for_whom;
      NEW.ai_offer_or_seek := OLD.ai_offer_or_seek;
      NEW.ai_confidence := OLD.ai_confidence;
      NEW.ai_processed_at := OLD.ai_processed_at;
      IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'listings'
          AND column_name = 'ai_topic'
      ) THEN
        NEW.ai_topic := OLD.ai_topic;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_listing_owner_fields_trigger ON public.listings;
CREATE TRIGGER protect_listing_owner_fields_trigger
BEFORE INSERT OR UPDATE ON public.listings
FOR EACH ROW EXECUTE FUNCTION public.protect_listing_owner_fields();

CREATE OR REPLACE FUNCTION public.protect_user_pass_empty()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.pass := NULL;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_user_pass_empty_trigger ON public."user";
CREATE TRIGGER protect_user_pass_empty_trigger
BEFORE INSERT OR UPDATE ON public."user"
FOR EACH ROW EXECUTE FUNCTION public.protect_user_pass_empty();

-- 5. Удаление аккаунта снимает пуш-токены этого пользователя.
CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF to_regclass('public.analytics_events') IS NOT NULL THEN
    DELETE FROM public.analytics_events WHERE user_id = uid;
  END IF;
  DELETE FROM public.listing_reports WHERE reporter_id = uid::text;
  DELETE FROM public.user_blocks WHERE blocker_id = uid::text OR blocked_user_id = uid::text;
  IF to_regclass('public.listing_comments') IS NOT NULL THEN
    IF to_regclass('public.listing_comment_reports') IS NOT NULL THEN
      DELETE FROM public.listing_comment_reports WHERE reporter_id = uid;
    END IF;
    DELETE FROM public.listing_comments WHERE user_id = uid;
  END IF;
  IF to_regclass('public.device_tokens') IS NOT NULL THEN
    DELETE FROM public.device_tokens WHERE user_id = uid;
  END IF;
  IF to_regclass('public.category_interests') IS NOT NULL THEN
    DELETE FROM public.category_interests WHERE user_id = uid;
  END IF;
  DELETE FROM public.listings WHERE user_id::text = uid::text;
  DELETE FROM public."user" WHERE id::text = uid::text;
  DELETE FROM auth.users WHERE id = uid;
END;
$$;

COMMIT;
