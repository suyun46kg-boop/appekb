-- Комментарии к объявлениям.
-- Читать могут все (и гости) — только видимые комментарии к видимым
-- объявлениям. Писать — только вошедшие, от своего имени. Удалить может автор
-- комментария или автор объявления. Жалобы — от вошедших; после 3 жалоб от
-- разных людей комментарий скрывается автоматически (App Store, правило 1.2).

create table if not exists public.listing_comments (
  id          uuid primary key default gen_random_uuid(),
  listing_id  uuid not null references public.listings(id) on delete cascade,
  user_id     uuid not null default auth.uid(),
  user_name   text not null default '',
  text        text not null check (char_length(text) between 1 and 500),
  is_hidden   boolean not null default false,
  created_at  timestamptz not null default now()
);

create index if not exists listing_comments_listing_idx
  on public.listing_comments (listing_id, created_at desc);

-- Ответ на комментарий: тому, кому ответили, приходит уведомление.
alter table public.listing_comments
  add column if not exists reply_to uuid
    references public.listing_comments(id) on delete set null;

-- Лимит частоты считается по автору.
create index if not exists listing_comments_user_idx
  on public.listing_comments (user_id, created_at desc);

create table if not exists public.listing_comment_reports (
  id          uuid primary key default gen_random_uuid(),
  comment_id  uuid not null references public.listing_comments(id) on delete cascade,
  reporter_id uuid not null default auth.uid(),
  reason      text not null default 'inappropriate',
  created_at  timestamptz not null default now(),
  unique (comment_id, reporter_id)
);

alter table public.listing_comments enable row level security;
alter table public.listing_comment_reports enable row level security;

-- Чтение: видимые комментарии к объявлениям, которые видит этот человек
-- (подзапрос подчиняется правилам RLS таблицы listings).
drop policy if exists listing_comments_read on public.listing_comments;
create policy listing_comments_read on public.listing_comments
  for select to anon, authenticated
  using (
    not is_hidden
    and exists (select 1 from public.listings l where l.id = listing_id)
  );

drop policy if exists listing_comments_insert_own on public.listing_comments;
create policy listing_comments_insert_own on public.listing_comments
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and not is_hidden
    and exists (select 1 from public.listings l where l.id = listing_id)
  );

drop policy if exists listing_comments_delete on public.listing_comments;
create policy listing_comments_delete on public.listing_comments
  for delete to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1 from public.listings l
      where l.id = listing_id and l.user_id::text = auth.uid()::text
    )
  );

drop policy if exists listing_comment_reports_insert_own on public.listing_comment_reports;
create policy listing_comment_reports_insert_own on public.listing_comment_reports
  for insert to authenticated
  with check (reporter_id = auth.uid());

grant select on public.listing_comments to anon, authenticated;
grant insert, delete on public.listing_comments to authenticated;
grant insert on public.listing_comment_reports to authenticated;

-- 3 жалобы от разных людей — комментарий скрывается.
create or replace function public.listing_comment_autohide()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Параллельные жалобы ждут друг друга, иначе 2-я и 3-я обе видели бы 2.
  -- NO KEY UPDATE, а не UPDATE: проверка внешнего ключа уже держит KEY SHARE.
  perform 1 from public.listing_comments
  where id = new.comment_id for no key update;
  if (select count(*) from public.listing_comment_reports
      where comment_id = new.comment_id) >= 3 then
    update public.listing_comments set is_hidden = true
    where id = new.comment_id;
  end if;
  return new;
end
$$;

drop trigger if exists listing_comment_autohide_trigger on public.listing_comment_reports;
create trigger listing_comment_autohide_trigger
  after insert on public.listing_comment_reports
  for each row execute function public.listing_comment_autohide();

-- Имя автора, время и видимость ставит сервер: клиент не может подписаться
-- чужим именем («Поддержка EKBKG») или закрепить комментарий наверху
-- будущей датой.
create or replace function public.listing_comment_before_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  last_minute int;
  last_hour int;
  phone text;
  word text;
  number_run int := 0;
begin
  -- Без ссылок и телефонов (10+ цифр): «пишите в WhatsApp …» — частая схема
  -- обмана. Те же правила — в приложении (commentHasContacts).
  if new.text ~* '(https?://|www\.|\m[a-z0-9-]+\.(ru|com|kg|me|org|net|site|io|app|link|ly|su|рф)\M)' then
    raise exception 'comment_contacts' using errcode = 'P0001';
  end if;
  for phone in
    select m[1] from regexp_matches(new.text, '(\+?\d[\d\s().-]{6,}\d)', 'g') as m
  loop
    if length(regexp_replace(phone, '\D', '', 'g')) >= 10 then
      raise exception 'comment_contacts' using errcode = 'P0001';
    end if;
  end loop;
  -- @ник в Telegram / Instagram.
  if new.text ~* '(^|[^a-z0-9_])@[a-z0-9_]{4,}' then
    raise exception 'comment_contacts' using errcode = 'P0001';
  end if;
  -- Номер словами: 6+ числительных (ru, ky) или групп цифр подряд.
  foreach word in array regexp_split_to_array(lower(new.text), '[^a-zа-яёөүң0-9]+')
  loop
    continue when word = '';
    if word ~ ('^(\d+|плюс|ноль|нуль|один|одна|два|две|три|четыре|пять|шесть|'
        'семь|восемь|девять|десять|одиннадцать|двенадцать|тринадцать|'
        'четырнадцать|пятнадцать|шестнадцать|семнадцать|восемнадцать|'
        'девятнадцать|двадцать|тридцать|сорок|пятьдесят|шестьдесят|семьдесят|'
        'восемьдесят|девяносто|сто|двести|триста|четыреста|пятьсот|шестьсот|'
        'семьсот|восемьсот|девятьсот|нөл|бир|эки|үч|төрт|беш|алты|жети|сегиз|'
        'тогуз|он|жыйырма|отуз|кырк|элүү|алтымыш|жетимиш|сексен|токсон|жүз)$') then
      number_run := number_run + 1;
      if number_run >= 6 then
        raise exception 'comment_contacts' using errcode = 'P0001';
      end if;
    else
      number_run := 0;
    end if;
  end loop;

  -- Против спама: не больше 5 комментариев в минуту и 30 в час.
  -- Приложение узнаёт ошибку по тексту comment_rate_limit.
  select count(*) filter (where created_at > now() - interval '1 minute'),
         count(*)
    into last_minute, last_hour
  from public.listing_comments
  where user_id = new.user_id and created_at > now() - interval '1 hour';
  if last_minute >= 5 or last_hour >= 30 then
    raise exception 'comment_rate_limit' using errcode = 'P0001';
  end if;

  -- Ответить можно только на видимый комментарий того же объявления.
  if new.reply_to is not null and not exists (
    select 1 from public.listing_comments c
    where c.id = new.reply_to and c.listing_id = new.listing_id
      and not c.is_hidden
  ) then
    new.reply_to := null;
  end if;

  new.created_at := now();
  new.is_hidden := false;
  new.user_name := coalesce((
    select u.name::text from public."user" u
    where u.id::text = auth.uid()::text
    limit 1
  ), '');
  return new;
end
$$;

drop trigger if exists listing_comment_before_insert_trigger on public.listing_comments;
create trigger listing_comment_before_insert_trigger
  before insert on public.listing_comments
  for each row execute function public.listing_comment_before_insert();

-- Уведомление продавцу о новом комментарии и тому, кому ответили
-- (функция notify-comment). Настройки — те же, что у пушей о новых
-- объявлениях (private.push_settings, category_push.sql).
create or replace function public.listing_comment_notify()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  settings private.push_settings%rowtype;
begin
  select * into settings from private.push_settings where id = 1;
  if settings.functions_url is not null and settings.admin_key is not null then
    perform net.http_post(
      url := settings.functions_url || '/notify-comment',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-admin-key', settings.admin_key
      ),
      body := jsonb_build_object('comment_id', new.id)
    );
  end if;
  return new;
exception when others then
  -- Комментарий важнее уведомления: ошибка пуша не отменяет вставку.
  raise warning 'listing_comment_notify: %', sqlerrm;
  return new;
end
$$;

drop trigger if exists listing_comment_notify_trigger on public.listing_comments;
create trigger listing_comment_notify_trigger
  after insert on public.listing_comments
  for each row execute function public.listing_comment_notify();

-- После применения: в lib/services/comments_service.dart поменять
-- defaultValue у kCommentsEnabled на true и выпустить обновление.
