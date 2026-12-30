-- Temporary category interests from search / engagement (3 days).
-- Run in Supabase Studio → SQL Editor after category_push.sql. Safe to re-run.
--
-- Flow:
--   * App records a root category interest when the user searches with a
--     category filter, contacts a seller, favorites/shares a listing, or
--     opens 3 listings in the same root category in one session.
--   * notify-new-listing also pushes to tokens whose interest has not expired.
--   * Permanent bell subscriptions stay in device_tokens.category_ids;
--     explicit unsubscribe blocks auto-interest on the client.

BEGIN;

CREATE TABLE IF NOT EXISTS public.category_interests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  fcm_token text NOT NULL,
  category_id integer NOT NULL,
  user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT category_interests_token_category_unique
    UNIQUE (fcm_token, category_id)
);

CREATE INDEX IF NOT EXISTS category_interests_active_idx
  ON public.category_interests (category_id, expires_at);

CREATE INDEX IF NOT EXISTS category_interests_token_idx
  ON public.category_interests (fcm_token);

ALTER TABLE public.category_interests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "category_interests_insert_anon" ON public.category_interests;
DROP POLICY IF EXISTS "category_interests_update_anon" ON public.category_interests;
DROP POLICY IF EXISTS "category_interests_insert_auth" ON public.category_interests;
DROP POLICY IF EXISTS "category_interests_update_auth" ON public.category_interests;
DROP POLICY IF EXISTS "category_interests_delete_auth" ON public.category_interests;

CREATE POLICY "category_interests_insert_anon"
  ON public.category_interests
  FOR INSERT
  TO anon
  WITH CHECK (user_id IS NULL);

CREATE POLICY "category_interests_update_anon"
  ON public.category_interests
  FOR UPDATE
  TO anon
  USING (user_id IS NULL)
  WITH CHECK (user_id IS NULL);

CREATE POLICY "category_interests_insert_auth"
  ON public.category_interests
  FOR INSERT
  TO authenticated
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

CREATE POLICY "category_interests_update_auth"
  ON public.category_interests
  FOR UPDATE
  TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id)
  WITH CHECK (user_id IS NULL OR auth.uid() = user_id);

CREATE POLICY "category_interests_delete_auth"
  ON public.category_interests
  FOR DELETE
  TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id);

REVOKE ALL ON TABLE public.category_interests FROM PUBLIC;
GRANT INSERT, UPDATE, DELETE ON TABLE public.category_interests
  TO anon, authenticated;

COMMIT;
