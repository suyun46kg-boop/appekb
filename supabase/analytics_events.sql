-- Run in Supabase SQL Editor (Dashboard → SQL → New query). Владелец применяет сам.
-- EKBKG: лёгкая продуктовая аналитика без рекламных SDK.
-- Клиент только пишет события; читать может service_role / SQL Editor.
-- Пока SQL не применён, приложение тихо пропускает трекинг (не падает).

create table if not exists public.analytics_events (
  id           uuid primary key default gen_random_uuid(),
  created_at   timestamptz not null default now(),
  event        text not null
                 check (char_length(event) between 2 and 64
                    and event ~ '^[a-z][a-z0-9_]*$'),
  props        jsonb not null default '{}'::jsonb
                 check (pg_column_size(props) <= 2048),
  device_id    text not null
                 check (char_length(device_id) between 8 and 64),
  user_id      uuid null,
  platform     text not null default 'unknown'
                 check (platform in ('ios', 'android', 'web', 'unknown')),
  app_version  text not null default ''
                 check (char_length(app_version) <= 32)
);

create index if not exists analytics_events_created_at_idx
  on public.analytics_events (created_at desc);

create index if not exists analytics_events_event_created_idx
  on public.analytics_events (event, created_at desc);

create index if not exists analytics_events_user_id_idx
  on public.analytics_events (user_id)
  where user_id is not null;

alter table public.analytics_events enable row level security;

-- Клиентам: только INSERT. SELECT / UPDATE / DELETE — нет.
drop policy if exists "analytics_events insert" on public.analytics_events;
create policy "analytics_events insert" on public.analytics_events
  for insert to anon, authenticated
  with check (
    user_id is null
    or user_id = auth.uid()
  );

-- В self-hosted Supabase у anon/authenticated часто уже есть ALL по схеме —
-- явно снимаем всё, кроме INSERT.
revoke all on table public.analytics_events from public;
revoke all on table public.analytics_events from anon, authenticated;
grant insert on table public.analytics_events to anon, authenticated;

-- Суточный срез для владельца (SQL Editor / service_role).
create or replace view public.analytics_daily
with (security_invoker = true)
as
select
  date_trunc('day', created_at) as day,
  event,
  platform,
  count(*)::bigint as cnt
from public.analytics_events
group by 1, 2, 3;

revoke all on public.analytics_daily from public, anon, authenticated;

-- Воронка создания объявления за 30 дней.
create or replace view public.analytics_listing_funnel_30d
with (security_invoker = true)
as
select
  count(*) filter (where event = 'listing_create_start')::bigint as starts,
  count(*) filter (where event = 'listing_create_success')::bigint as successes
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event in ('listing_create_start', 'listing_create_success');

revoke all on public.analytics_listing_funnel_30d from public, anon, authenticated;
