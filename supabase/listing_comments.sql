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
begin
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

-- После применения: в lib/services/comments_service.dart поменять
-- defaultValue у kCommentsEnabled на true и выпустить обновление.
