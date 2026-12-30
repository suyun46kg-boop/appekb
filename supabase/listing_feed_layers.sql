-- 4 слоя ленты. Safe to re-run.
-- 1) Ручной закреп (listing_pins.position < 1000)
-- 2) «Топ» после «Поделиться» (position >= 1000, обычно 1000, на 3 дня)
-- 3) Свежие из приложения (origin = app, младше app_fresh_days)
-- 4) Остальное: старые из приложения + весь парсинг (origin = parse)
--
-- Парсинг сейчас — аккаунт EKBKG; колонка origin, чтобы дальше не зависеть от имени.

BEGIN;

-- Аккаунт, с которого льётся парсинг (EKBKG).
-- Свежие из приложения держатся в 3-м слое столько дней.
ALTER TABLE public.app_config
  ADD COLUMN IF NOT EXISTS parse_user_id uuid,
  ADD COLUMN IF NOT EXISTS app_fresh_days integer NOT NULL DEFAULT 3;

UPDATE public.app_config
SET parse_user_id = coalesce(
      parse_user_id,
      'a3be034e-979d-470d-968e-5c9391ebfb87'::uuid
    ),
    app_fresh_days = coalesce(app_fresh_days, 3)
WHERE id = 'default';

ALTER TABLE public.listings
  ADD COLUMN IF NOT EXISTS origin text;

UPDATE public.listings l
SET origin = CASE
  WHEN l.user_id = (SELECT parse_user_id FROM public.app_config WHERE id = 'default')
    THEN 'parse'
  ELSE 'app'
END
WHERE l.origin IS NULL
   OR l.origin NOT IN ('app', 'parse');

ALTER TABLE public.listings
  ALTER COLUMN origin SET DEFAULT 'app',
  ALTER COLUMN origin SET NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'listings_origin_check'
      AND conrelid = 'public.listings'::regclass
  ) THEN
    ALTER TABLE public.listings
      ADD CONSTRAINT listings_origin_check
      CHECK (origin IN ('app', 'parse'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS listings_origin_created_at_idx
  ON public.listings (origin, created_at DESC);

-- Клиент не может выдать парсинг за приложение и наоборот.
CREATE OR REPLACE FUNCTION public.protect_listing_origin()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- Аккаунт парсинга (EKBKG) → parse, остальные вошедшие → app.
    -- service_role без uid может сам поставить origin = parse.
    IF auth.uid() IS NOT NULL THEN
      IF NEW.user_id = (SELECT parse_user_id FROM public.app_config WHERE id = 'default') THEN
        NEW.origin := 'parse';
      ELSE
        NEW.origin := 'app';
      END IF;
    ELSIF NEW.origin IS NULL OR NEW.origin NOT IN ('app', 'parse') THEN
      NEW.origin := 'app';
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    IF auth.uid() IS NOT NULL THEN
      NEW.origin := OLD.origin;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_listing_origin ON public.listings;
CREATE TRIGGER protect_listing_origin
  BEFORE INSERT OR UPDATE ON public.listings
  FOR EACH ROW EXECUTE FUNCTION public.protect_listing_origin();

-- Слой для сортировки (1..4). Истёкшие пины не считаются.
CREATE OR REPLACE FUNCTION public.listing_feed_layer(
  p_origin text,
  p_created_at timestamp,
  p_pin_position integer,
  p_pinned_until timestamptz,
  p_fresh_days integer DEFAULT 3
)
RETURNS integer
LANGUAGE sql
STABLE
AS $$
  SELECT CASE
    WHEN p_pin_position IS NOT NULL
         AND (p_pinned_until IS NULL OR p_pinned_until > now())
         AND p_pin_position < 1000 THEN 1
    WHEN p_pin_position IS NOT NULL
         AND (p_pinned_until IS NULL OR p_pinned_until > now()) THEN 2
    WHEN p_origin = 'app'
         AND coalesce(p_created_at, '-infinity'::timestamp)
             > (now() - make_interval(days => greatest(0, coalesce(p_fresh_days, 3))))::timestamp
      THEN 3
    ELSE 4
  END;
$$;

-- Вид для ленты: те же колонки listings + feed_layer + pin для значка «Топ».
-- security_invoker: RLS listings применяется как при прямом SELECT.
DROP VIEW IF EXISTS public.listings_feed;
CREATE VIEW public.listings_feed
WITH (security_invoker = true)
AS
SELECT
  l.*,
  public.listing_feed_layer(
    l.origin,
    l.created_at,
    p.position,
    p.pinned_until,
    (SELECT app_fresh_days FROM public.app_config WHERE id = 'default')
  ) AS feed_layer,
  CASE
    WHEN p.listing_id IS NOT NULL
         AND (p.pinned_until IS NULL OR p.pinned_until > now())
      THEN p.position
    ELSE NULL
  END AS pin_position,
  CASE
    WHEN p.listing_id IS NOT NULL
         AND (p.pinned_until IS NULL OR p.pinned_until > now())
      THEN jsonb_build_object('position', p.position)
    ELSE NULL
  END AS listing_pins
FROM public.listings l
LEFT JOIN public.listing_pins p ON p.listing_id = l.id;

GRANT SELECT ON public.listings_feed TO anon, authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
