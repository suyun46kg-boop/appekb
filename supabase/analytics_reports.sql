-- Run in Supabase SQL Editor (Dashboard → SQL → New query). Владелец применяет сам.
-- EKBKG: отчёты по analytics_events. Нужен уже применённый analytics_events.sql.
-- Безопасно: создаёт только представления (views), данные и таблицы не меняет.
-- Видны только владельцу (SQL Editor / service_role), приложению закрыты.
-- «Человек» здесь = устройство (device_id). Дни — по Екатеринбургу.

-- 1. Люди по дням: select * from analytics_people_daily order by day desc;
create or replace view public.analytics_people_daily
with (security_invoker = true) as
select
  (created_at at time zone 'Asia/Yekaterinburg')::date as day,
  count(distinct device_id) as people,
  count(distinct device_id) filter (where event = 'listing_view') as viewed_listing,
  count(distinct device_id) filter (where event = 'search') as searched,
  count(distinct device_id) filter (where event = 'contact_tap') as contacted,
  count(distinct device_id) filter (where event = 'listing_create_start') as started_listing,
  count(distinct device_id) filter (where event = 'listing_create_success') as published,
  count(distinct device_id) filter (where event = 'auth_success') as signed_in
from public.analytics_events
group by 1;

-- 2. На чём срывается публикация, 30 дней.
--    kind = error: ошибка (шаг и причина); exit: ушёл, первое пустое поле.
create or replace view public.analytics_publish_problems_30d
with (security_invoker = true) as
select
  case event when 'listing_create_error' then 'error' else 'exit' end as kind,
  case event when 'listing_create_error' then props->>'step'
       else props->>'first_missing' end as place,
  case event when 'listing_create_error' then props->>'reason'
       when 'listing_create_exit' then
         case when props->>'tried' = 'true' then 'tried_to_publish'
              else 'did_not_try' end
  end as reason,
  count(*) as times,
  count(distinct device_id) as people
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event in ('listing_create_error', 'listing_create_exit')
group by 1, 2, 3;

-- 3. Поиск без результата по категориям, 30 дней (category_id пусто = без фильтра).
--    Старые версии приложения не присылали results — они не считаются.
create or replace view public.analytics_search_empty_30d
with (security_invoker = true) as
select
  props->>'source' as source,
  props->>'category_id' as category_id,
  count(*) as searches,
  count(*) filter (where props->>'results' = '0') as empty,
  round(100.0 * count(*) filter (where props->>'results' = '0') / count(*), 1)
    as empty_percent
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event = 'search'
  and props ? 'results'
group by 1, 2;

-- 4. Вход и регистрация, 30 дней (людей на каждом шаге и причины ошибок).
create or replace view public.analytics_auth_30d
with (security_invoker = true) as
select
  props->>'method' as method,
  event,
  coalesce(props->>'reason', '') as reason,
  count(*) as times,
  count(distinct device_id) as people
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event in ('auth_start', 'auth_password_step', 'auth_success', 'auth_error')
group by 1, 2, 3;

-- 5. Откуда открывают объявления и откуда звонят, 30 дней.
create or replace view public.analytics_listing_sources_30d
with (security_invoker = true) as
select
  coalesce(props->>'source', 'old_version') as source,
  count(*) filter (where event = 'listing_view') as views,
  count(distinct device_id) filter (where event = 'listing_view') as viewers,
  count(*) filter (where event = 'contact_tap') as contacts,
  count(distinct device_id) filter (where event = 'contact_tap') as contacted_people
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event in ('listing_view', 'contact_tap')
  and not (props ? 'shop_id')
group by 1;

-- 6. Магазины, 30 дней: сколько зашли и сколько написали / позвонили.
create or replace view public.analytics_shops_30d
with (security_invoker = true) as
select
  props->>'shop_id' as shop_id,
  count(distinct device_id) filter (where event = 'shop_view') as visitors,
  count(*) filter (where event = 'contact_tap'
                     and props->>'channel' = 'whatsapp') as whatsapp_taps,
  count(*) filter (where event = 'contact_tap'
                     and props->>'channel' = 'phone') as phone_taps,
  count(distinct device_id) filter (where event = 'contact_tap') as contacted_people
from public.analytics_events
where created_at >= now() - interval '30 days'
  and event in ('shop_view', 'contact_tap')
  and props ? 'shop_id'
group by 1;

revoke all on
  public.analytics_people_daily,
  public.analytics_publish_problems_30d,
  public.analytics_search_empty_30d,
  public.analytics_auth_30d,
  public.analytics_listing_sources_30d,
  public.analytics_shops_30d
from public, anon, authenticated;
