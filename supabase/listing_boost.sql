-- Поднятие объявлений: «Отправьте 5 друзьям — поставим на первое место».
-- Run in Supabase Studio -> SQL Editor after ugc_moderation.sql,
-- app_config.sql and category_push.sql. Safe to re-run.
--
-- Flow:
--   * Feeds sort by listings.sort_at. It equals the publish time and moves to
--     now() when the listing is boosted; created_at never changes.
--   * A share counts when the author shares to a messenger and stays there
--     5+ seconds: the app calls record_listing_share_tap(listing, app), at
--     most every 10 s. Friends opening the link are not counted.
--   * After boost_shares_needed shares since the last boost (and at least
--     boost_cooldown_days after it) the listing is boosted: moved up in the
--     feed, pinned to «Топ» for boost_pin_days and, if boost_push_enabled,
--     pushed to category subscribers.
--   * Admins boost through admin_boost_listing() and pin through listing_pins
--     (admin-content, service role).
--   * Nothing is counted until app_config.boost_enabled = true.

BEGIN;

-- 1. Sort key ----------------------------------------------------------------
ALTER TABLE public.listings ADD COLUMN IF NOT EXISTS sort_at timestamptz;
UPDATE public.listings SET sort_at = coalesce(created_at, now()) WHERE sort_at IS NULL;
ALTER TABLE public.listings
  ALTER COLUMN sort_at SET DEFAULT now(),
  ALTER COLUMN sort_at SET NOT NULL;

CREATE INDEX IF NOT EXISTS listings_sort_at_idx
  ON public.listings (sort_at DESC);
CREATE INDEX IF NOT EXISTS listings_category_sort_at_idx
  ON public.listings (category_id, sort_at DESC);

-- Clients can never move their own listing up. Only private.boost_listing()
-- (which sets ekb.boosting for its own statement) and the service role can.
CREATE OR REPLACE FUNCTION public.protect_listing_sort_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF auth.role() IN ('anon', 'authenticated')
     AND coalesce(current_setting('ekb.boosting', true), '') <> 'on' THEN
    IF TG_OP = 'INSERT' THEN
      NEW.sort_at := now();
    ELSE
      NEW.sort_at := OLD.sort_at;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_listing_sort_at_trigger ON public.listings;
CREATE TRIGGER protect_listing_sort_at_trigger
BEFORE INSERT OR UPDATE ON public.listings
FOR EACH ROW EXECUTE FUNCTION public.protect_listing_sort_at();

-- 2. Settings (editable from the admin panel, read by the app) ---------------
ALTER TABLE public.app_config
  ADD COLUMN IF NOT EXISTS boost_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS boost_shares_needed integer NOT NULL DEFAULT 5,
  ADD COLUMN IF NOT EXISTS boost_cooldown_days integer NOT NULL DEFAULT 7,
  ADD COLUMN IF NOT EXISTS boost_push_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS boost_pin_days integer NOT NULL DEFAULT 3;

-- 3. Tables ------------------------------------------------------------------
-- One row per friend who opened the link.
CREATE TABLE IF NOT EXISTS public.listing_shares (
  listing_id uuid NOT NULL REFERENCES public.listings(id) ON DELETE CASCADE,
  visitor_id text NOT NULL CHECK (char_length(visitor_id) BETWEEN 8 AND 64),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (listing_id, visitor_id)
);
CREATE INDEX IF NOT EXISTS listing_shares_listing_time_idx
  ON public.listing_shares (listing_id, created_at);
-- Where the author shared to (package / activity type), for statistics.
ALTER TABLE public.listing_shares
  ADD COLUMN IF NOT EXISTS channel text CHECK (char_length(channel) <= 128);

-- History of boosts: by shares or by an admin.
CREATE TABLE IF NOT EXISTS public.listing_boosts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  listing_id uuid NOT NULL REFERENCES public.listings(id) ON DELETE CASCADE,
  source text NOT NULL CHECK (source IN ('shares', 'admin')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS listing_boosts_listing_time_idx
  ON public.listing_boosts (listing_id, created_at DESC);

-- Pinned above the feed by an admin, ordered by position.
CREATE TABLE IF NOT EXISTS public.listing_pins (
  listing_id uuid PRIMARY KEY REFERENCES public.listings(id) ON DELETE CASCADE,
  position integer NOT NULL DEFAULT 0,
  pinned_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS listing_pins_position_idx
  ON public.listing_pins (position);

ALTER TABLE public.listing_shares ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.listing_boosts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.listing_pins ENABLE ROW LEVEL SECURITY;

-- Shares and boosts are reachable only through the functions below.
REVOKE ALL ON public.listing_shares FROM anon, authenticated;
REVOKE ALL ON public.listing_boosts FROM anon, authenticated;

REVOKE ALL ON public.listing_pins FROM anon, authenticated;
GRANT SELECT ON public.listing_pins TO anon, authenticated;
DROP POLICY IF EXISTS listing_pins_read_active ON public.listing_pins;
CREATE POLICY listing_pins_read_active ON public.listing_pins
  FOR SELECT TO anon, authenticated
  USING (pinned_until IS NULL OR pinned_until > now());

-- 4. Boost ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.boost_listing(
  p_listing_id uuid,
  p_source text,
  p_push boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  settings private.push_settings%ROWTYPE;
  pin_days integer;
BEGIN
  PERFORM set_config('ekb.boosting', 'on', true);
  UPDATE public.listings SET sort_at = now() WHERE id = p_listing_id;
  PERFORM set_config('ekb.boosting', '', true);

  INSERT INTO public.listing_boosts (listing_id, source)
  VALUES (p_listing_id, p_source);

  -- Earned «Топ» for boost_pin_days. Earned pins go after admin ones
  -- (position 1000); an admin pin keeps its position and longer term.
  IF p_source = 'shares' THEN
    SELECT boost_pin_days INTO pin_days FROM public.app_config WHERE id = 'default';
    IF coalesce(pin_days, 0) > 0 THEN
      INSERT INTO public.listing_pins (listing_id, position, pinned_until)
      VALUES (p_listing_id, 1000, now() + make_interval(days => pin_days))
      ON CONFLICT (listing_id) DO UPDATE
        SET pinned_until = CASE
          WHEN listing_pins.pinned_until IS NULL THEN NULL
          ELSE greatest(listing_pins.pinned_until, EXCLUDED.pinned_until)
        END;
    END IF;
  END IF;

  IF p_push THEN
    SELECT * INTO settings FROM private.push_settings WHERE id = 1;
    IF settings.functions_url IS NOT NULL AND settings.admin_key IS NOT NULL THEN
      PERFORM net.http_post(
        url := settings.functions_url || '/notify-new-listing',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-admin-key', settings.admin_key
        ),
        body := jsonb_build_object('listing_id', p_listing_id, 'reason', 'boost')
      );
    END IF;
  END IF;
END;
$$;
ALTER FUNCTION private.boost_listing(uuid, text, boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.boost_listing(uuid, text, boolean)
  FROM PUBLIC, anon, authenticated;

-- Boost once enough shares came in since the last boost and the cooldown
-- passed. Caller holds the listing row lock.
CREATE OR REPLACE FUNCTION private.maybe_boost_listing(p_listing_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cfg public.app_config%ROWTYPE;
  last_boost timestamptz;
  shares integer;
BEGIN
  SELECT * INTO cfg FROM public.app_config WHERE id = 'default';

  SELECT max(created_at) INTO last_boost
  FROM public.listing_boosts
  WHERE listing_id = p_listing_id AND source = 'shares';

  SELECT count(*) INTO shares
  FROM public.listing_shares
  WHERE listing_id = p_listing_id
    AND created_at > coalesce(last_boost, '-infinity'::timestamptz);

  IF shares >= greatest(1, cfg.boost_shares_needed)
     AND (last_boost IS NULL
          OR last_boost < now() - make_interval(days => cfg.boost_cooldown_days)) THEN
    PERFORM private.boost_listing(p_listing_id, 'shares', cfg.boost_push_enabled);
    RETURN true;
  END IF;
  RETURN false;
END;
$$;
ALTER FUNCTION private.maybe_boost_listing(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.maybe_boost_listing(uuid)
  FROM PUBLIC, anon, authenticated;

-- Progress for the author's screen: only counts, no visitor data.
CREATE OR REPLACE FUNCTION public.get_listing_boost_progress(p_listing_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cfg public.app_config%ROWTYPE;
  last_boost timestamptz;
  shares integer;
  needed integer;
BEGIN
  SELECT * INTO cfg FROM public.app_config WHERE id = 'default';
  IF NOT coalesce(cfg.boost_enabled, false) THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;
  needed := greatest(1, cfg.boost_shares_needed);

  SELECT max(created_at) INTO last_boost
  FROM public.listing_boosts
  WHERE listing_id = p_listing_id AND source = 'shares';

  SELECT count(*) INTO shares
  FROM public.listing_shares
  WHERE listing_id = p_listing_id
    AND created_at > coalesce(last_boost, '-infinity'::timestamptz);

  RETURN jsonb_build_object(
    'enabled', true,
    'shares', least(shares, needed),
    'needed', needed,
    'boosted_at', last_boost,
    'next_boost_at', last_boost + make_interval(days => cfg.boost_cooldown_days)
  );
END;
$$;
ALTER FUNCTION public.get_listing_boost_progress(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_listing_boost_progress(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_listing_boost_progress(uuid)
  TO anon, authenticated;

-- Link visits are no longer counted (anyone could call this anonymously).
DROP FUNCTION IF EXISTS public.record_listing_share(uuid, text);

-- Called by the app: the author shared to a messenger and stayed there 5+ s
-- (the app checks both). Only the signed-in author, at most every 10 s.
CREATE OR REPLACE FUNCTION public.record_listing_share_tap(
  p_listing_id uuid,
  p_app text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cfg public.app_config%ROWTYPE;
  listing record;
BEGIN
  SELECT * INTO cfg FROM public.app_config WHERE id = 'default';
  IF NOT coalesce(cfg.boost_enabled, false) THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;

  SELECT id, user_id, moderation_status INTO listing
  FROM public.listings
  WHERE id = p_listing_id
  FOR UPDATE;
  IF NOT FOUND
     OR coalesce(listing.moderation_status, 'active') <> 'active'
     OR auth.uid() IS NULL
     OR listing.user_id::text <> auth.uid()::text THEN
    RETURN jsonb_build_object('enabled', true, 'counted', false);
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.listing_shares
    WHERE listing_id = p_listing_id
      AND visitor_id LIKE 'tap:%'
      AND created_at > now() - interval '10 seconds'
  ) THEN
    RETURN jsonb_build_object('enabled', true, 'counted', false);
  END IF;

  INSERT INTO public.listing_shares (listing_id, visitor_id, channel)
  VALUES (p_listing_id, 'tap:' || gen_random_uuid()::text, left(p_app, 128));

  RETURN jsonb_build_object(
    'enabled', true,
    'counted', true,
    'boosted', private.maybe_boost_listing(p_listing_id)
  );
END;
$$;
ALTER FUNCTION public.record_listing_share_tap(uuid, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_listing_share_tap(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_listing_share_tap(uuid, text) TO authenticated;

-- Admin panel (admin-content runs with the service role).
CREATE OR REPLACE FUNCTION public.admin_boost_listing(
  p_listing_id uuid,
  p_push boolean DEFAULT false
)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT private.boost_listing(p_listing_id, 'admin', p_push);
$$;
ALTER FUNCTION public.admin_boost_listing(uuid, boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_boost_listing(uuid, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_boost_listing(uuid, boolean) TO service_role;

COMMIT;
