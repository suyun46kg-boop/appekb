-- Откат supabase/listing_boost.sql. Удаляет историю поднятий и закреплений.
-- Before running, switch the app feeds back to created_at.

BEGIN;

DROP FUNCTION IF EXISTS public.admin_boost_listing(uuid, boolean);
DROP FUNCTION IF EXISTS public.record_listing_share_tap(uuid, text);
DROP FUNCTION IF EXISTS public.record_listing_share(uuid, text);
DROP FUNCTION IF EXISTS public.get_listing_boost_progress(uuid);
DROP FUNCTION IF EXISTS private.maybe_boost_listing(uuid);
DROP FUNCTION IF EXISTS private.boost_listing(uuid, text, boolean);

DROP TABLE IF EXISTS public.listing_pins;
DROP TABLE IF EXISTS public.listing_boosts;
DROP TABLE IF EXISTS public.listing_shares;

ALTER TABLE public.app_config
  DROP COLUMN IF EXISTS boost_enabled,
  DROP COLUMN IF EXISTS boost_shares_needed,
  DROP COLUMN IF EXISTS boost_cooldown_days,
  DROP COLUMN IF EXISTS boost_push_enabled,
  DROP COLUMN IF EXISTS boost_pin_days;

DROP TRIGGER IF EXISTS protect_listing_sort_at_trigger ON public.listings;
DROP FUNCTION IF EXISTS public.protect_listing_sort_at();
DROP INDEX IF EXISTS public.listings_sort_at_idx;
DROP INDEX IF EXISTS public.listings_category_sort_at_idx;
ALTER TABLE public.listings DROP COLUMN IF EXISTS sort_at;

COMMIT;
