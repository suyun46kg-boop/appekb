-- Sabr AI: поля разметки, районы, поиск, журнал.
-- Владелец применяет сам в SQL Editor. Edge-функции выкладывает отдельно.
-- Разметку объявлений Dos Ai не делает: метки пишет другой агент.

-- ---------------------------------------------------------------------------
-- 1. Колонки разметки на listings (все необязательные)
-- ---------------------------------------------------------------------------

alter table public.listings
  add column if not exists ai_subtype text
    check (ai_subtype is null or ai_subtype in (
      'bed', 'room', 'flat', 'studio', 'unrecognized'
    )),
  add column if not exists ai_offer_or_seek text
    check (ai_offer_or_seek is null or ai_offer_or_seek in (
      'offer', 'seek', 'unclear'
    )),
  add column if not exists ai_for_whom text
    check (ai_for_whom is null or ai_for_whom in (
      'male', 'female', 'family', 'any', 'unspecified'
    )),
  add column if not exists ai_district text,
  add column if not exists ai_confidence text
    check (ai_confidence is null or ai_confidence in ('high', 'low')),
  add column if not exists ai_manual boolean not null default false,
  add column if not exists ai_processed_at timestamptz;

create index if not exists listings_ai_subtype_idx
  on public.listings (ai_subtype)
  where ai_subtype is not null;

create index if not exists listings_ai_district_idx
  on public.listings (ai_district)
  where ai_district is not null;

create index if not exists listings_ai_offer_or_seek_idx
  on public.listings (ai_offer_or_seek)
  where ai_offer_or_seek is not null;

create index if not exists listings_ai_processed_at_idx
  on public.listings (ai_processed_at)
  where ai_processed_at is null and ai_manual = false;

comment on column public.listings.ai_subtype is
  'Sabr AI: bed / room / flat / studio / unrecognized';
comment on column public.listings.ai_offer_or_seek is
  'Sabr AI: offer = сдают/берут соседа, seek = сами ищут жильё';
comment on column public.listings.ai_for_whom is
  'Sabr AI: кому подходит объявление';
comment on column public.listings.ai_district is
  'Sabr AI: id из sabr_districts';
comment on column public.listings.ai_manual is
  'true — владелец правил руками, агент не перезаписывает';

-- ---------------------------------------------------------------------------
-- 2. Справочник районов
-- ---------------------------------------------------------------------------

create table if not exists public.sabr_districts (
  id         text primary key
               check (id ~ '^[a-z0-9-]+$'),
  name_ru    text not null,
  name_ky    text not null default '',
  stem       text not null,
  sort_order int not null default 100
);

alter table public.sabr_districts enable row level security;

drop policy if exists "sabr_districts read" on public.sabr_districts;
create policy "sabr_districts read" on public.sabr_districts
  for select to anon, authenticated
  using (true);

revoke all on table public.sabr_districts from public;
grant select on table public.sabr_districts to anon, authenticated;

insert into public.sabr_districts (id, name_ru, name_ky, stem, sort_order) values
  ('center', 'центр', 'борбор', 'центр', 10),
  ('uralmash', 'Уралмаш', 'Уралмаш', 'уралмаш', 20),
  ('elmash', 'Эльмаш', 'Эльмаш', 'эльмаш', 30),
  ('himmash', 'Химмаш', 'Химмаш', 'химмаш', 40),
  ('vtorchermet', 'Вторчермет', 'Вторчермет', 'вторч', 50),
  ('vtuzgorodok', 'Втузгородок', 'Втузгородок', 'втуз', 60),
  ('zhbi', 'ЖБИ', 'ЖБИ', 'жби', 70),
  ('botanika', 'Ботаника', 'Ботаника', 'ботани', 80),
  ('akadem', 'Академический', 'Академический', 'академ', 90),
  ('shirokaya', 'Широкая Речка', 'Широкая Речка', 'речк', 100),
  ('pionerka', 'Пионерский', 'Пионерский', 'пионер', 110),
  ('sortirovka', 'Сортировка', 'Сортировка', 'сортиров', 120),
  ('avtovokzal', 'Автовокзал', 'Автовокзал', 'автовокзал', 130),
  ('vokzal', 'Вокзал', 'Вокзал', 'вокзал', 140),
  ('viz', 'ВИЗ', 'ВИЗ', 'виз', 150),
  ('yugo-zapad', 'Юго-Запад', 'Юго-Запад', 'запад', 160),
  ('uktus', 'Уктус', 'Уктус', 'уктус', 170),
  ('elizavet', 'Елизавет', 'Елизавет', 'елизавет', 180),
  ('kompressorny', 'Компрессорный', 'Компрессорный', 'компрессорн', 190),
  ('shartash', 'Шарташ', 'Шарташ', 'шарташ', 200),
  ('sinie-kamni', 'Синие Камни', 'Синие Камни', 'камн', 210),
  ('parkovy', 'Парковый', 'Парковый', 'парков', 220),
  ('zarechny', 'Заречный', 'Заречный', 'заречн', 230),
  ('koltsovo', 'Кольцово', 'Кольцово', 'кольцов', 240),
  ('nizhneisetsk', 'Нижнеисетский', 'Нижнеисетский', 'исетск', 250),
  ('7-klyuchey', 'Семь Ключей', 'Семь Ключей', 'ключ', 260),
  ('solnechny', 'Солнечный', 'Солнечный', 'солнечн', 270),
  ('taganka', 'Таганский ряд', 'Таганский ряд', 'таган', 280),
  ('pyshma', 'Верхняя Пышма', 'Верхняя Пышма', 'пышм', 290),
  ('berezovsky', 'Берёзовский', 'Берёзовский', 'зовск', 300),
  ('verh-isetsky', 'Верх-Исетский', 'Верх-Исетский', 'исетск', 310),
  ('chkalovsky', 'Чкаловский', 'Чкаловский', 'чкаловск', 320),
  ('ordzhonikidzevsky', 'Орджоникидзевский', 'Орджоникидзевский', 'орджоникидз', 330),
  ('kirovsky', 'Кировский', 'Кировский', 'кировск', 340),
  ('leninsky', 'Ленинский', 'Ленинский', 'ленинск', 350),
  ('oktyabrsky', 'Октябрьский', 'Октябрьский', 'октябрьск', 360),
  ('zheleznodorozhny', 'Железнодорожный', 'Железнодорожный', 'железнодорожн', 370)
on conflict (id) do update set
  name_ru = excluded.name_ru,
  name_ky = excluded.name_ky,
  stem = excluded.stem,
  sort_order = excluded.sort_order;

alter table public.listings
  drop constraint if exists listings_ai_district_fkey;
alter table public.listings
  add constraint listings_ai_district_fkey
  foreign key (ai_district) references public.sabr_districts (id);

-- ---------------------------------------------------------------------------
-- 3. Инструкция помощника (меняется без обновления приложения)
-- ---------------------------------------------------------------------------

create table if not exists public.sabr_config (
  key         text primary key
                check (key ~ '^[a-z][a-z0-9_]*$'),
  value       jsonb not null default '{}'::jsonb,
  updated_at  timestamptz not null default now()
);

alter table public.sabr_config enable row level security;

-- Читать может только service_role (edge-функции). Клиентам — нет.
revoke all on table public.sabr_config from public, anon, authenticated;

insert into public.sabr_config (key, value) values
  ('llm_settings', jsonb_build_object(
    'provider', 'auto',
    'model', null
  )),
  ('assistant_prompt', jsonb_build_object(
    'ru',
    $prompt$
Ты помощник Sabr AI в приложении EKBKG для кыргызов в Екатеринбурге.
Отвечай на языке пользователя (русский или кыргызский). Коротко и просто.

Правила:
1. Показывай только объявления из базы. Не выдумывай цены, фото, адреса, телефоны.
2. Сначала покажи объявления, потом один вопрос с кнопками, если чего-то не хватает.
3. Спрашивай только тип жилья, район и «кому». Цену 3 месяца не спрашивай.
4. Если ничего нет — скажи честно и покажи ближайшее по смыслу.
5. «Квартира» без уточнения — намерение найти жильё, не отдельную квартиру.
6. «Бир бала алабыз», «шерик керек» — это койко-место (предлагают), не квартира.
7. «Квартира керек» — человек сам ищет жильё.
8. Не отвечай на юридические и миграционные вопросы из головы.
$prompt$
  )),
  ('parse_prompt', jsonb_build_object(
    'ru',
    $prompt$
Ты разбираешь объявления доски для кыргызов в Екатеринбурге.
Тексты на русском, кыргызском или вперемешку, с ошибками.
Цену не трогай. Верни только JSON.
$prompt$
  ))
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- 4. Журнал запросов, где помощник ошибся / ничего не нашёл
-- ---------------------------------------------------------------------------

create table if not exists public.sabr_query_log (
  id           uuid primary key default gen_random_uuid(),
  created_at   timestamptz not null default now(),
  user_id      uuid null,
  device_id    text null,
  message      text not null
                 check (char_length(message) between 1 and 500),
  topic        text null,
  result_count int not null default 0,
  provider     text not null default 'stub'
                 check (provider in ('stub', 'grok', 'deepseek', 'gigachat', 'on_device')),
  props        jsonb not null default '{}'::jsonb
);

create index if not exists sabr_query_log_created_at_idx
  on public.sabr_query_log (created_at desc);

alter table public.sabr_query_log enable row level security;

-- Пишет только service_role из edge-функции.
revoke all on table public.sabr_query_log from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Поиск по меткам Sabr AI
-- ---------------------------------------------------------------------------

create or replace function public.sabr_search(
  p_subtype text default null,
  p_offer_or_seek text default 'offer',
  p_for_whom text default null,
  p_district text default null,
  p_period_days int default null,
  p_limit int default 20
)
returns setof public.listings
language sql
stable
security invoker
set search_path = public
as $$
  select l.*
  from public.listings l
  where (l.moderation_status is null or l.moderation_status = 'active')
    and l.category_id in (3, 301) -- жильё + «сдаётся»
    and (p_offer_or_seek is null
         or l.ai_offer_or_seek is null
         or l.ai_offer_or_seek = p_offer_or_seek)
    and (p_subtype is null
         or l.ai_subtype is null
         or l.ai_subtype = p_subtype
         or (p_subtype = 'flat' and l.ai_subtype = 'studio'))
    and (p_for_whom is null
         or p_for_whom = 'any'
         or l.ai_for_whom is null
         or l.ai_for_whom in ('any', 'unspecified', p_for_whom))
    and (p_district is null or l.ai_district = p_district)
    and (p_period_days is null
         or l.created_at >= now() - make_interval(days => p_period_days))
  order by l.created_at desc nulls last
  limit least(greatest(coalesce(p_limit, 20), 1), 40);
$$;

revoke all on function public.sabr_search(
  text, text, text, text, int, int
) from public;
grant execute on function public.sabr_search(
  text, text, text, text, int, int
) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 6. Разметку объявлений Dos Ai не делает: метки пишет другой агент.
--    Старый триггер sabr-parse снимаем, если он ещё есть.
-- ---------------------------------------------------------------------------

drop trigger if exists notify_sabr_parse_trigger on public.listings;
drop function if exists public.notify_sabr_parse();
