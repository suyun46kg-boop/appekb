-- Dos Ai: тема объявления для всех категорий (не только жильё).
-- Безопасно накатывать поверх sabr_ai.sql.

alter table public.listings
  add column if not exists ai_topic text;

alter table public.listings
  drop constraint if exists listings_ai_topic_check;

alter table public.listings
  add constraint listings_ai_topic_check
  check (
    ai_topic is null or ai_topic in (
      'housing', 'job', 'taxi', 'auto', 'services', 'sell', 'other'
    )
  );

create index if not exists listings_ai_topic_idx
  on public.listings (ai_topic)
  where ai_topic is not null;

comment on column public.listings.ai_topic is
  'Dos Ai: housing|job|taxi|auto|services|sell|other';
