-- Run this in Supabase SQL Editor (Dashboard → SQL → New query). Владелец применяет сам.
-- EKBKG: цифры «О нас», которые задаются вручную.
-- Безопасно для работающего приложения: только новая таблица
-- (create if not exists), существующих таблиц и функций не трогает.
-- Пока SQL не применён, экран «О нас» просто скрывает блок с цифрами.
-- Одна строка. Меняешь ячейку в панели Supabase, и у всех сразу обновляется.

create table if not exists public.app_stats (
  id              int primary key default 1 check (id = 1),  -- всегда одна строка
  users_text      text not null default '1 500+',   -- «скачали приложение» и «Ваше объявление увидят … человек»
  listings_text   text not null default '0',        -- «объявлений сейчас»
  new_week_text   text not null default '0',        -- «новых за неделю»
  views_week_text text not null default '0',        -- «просмотров за неделю»
  updated_at      timestamptz not null default now()
);

insert into public.app_stats (id) values (1)
on conflict (id) do nothing;

-- Читать могут все (и без регистрации), менять только через панель / service key
alter table public.app_stats enable row level security;

drop policy if exists "app_stats read" on public.app_stats;
create policy "app_stats read" on public.app_stats
  for select using (true);

-- Явно открываем чтение для приложения (в новых проектах Supabase
-- новые таблицы могут быть закрыты для Data API по умолчанию).
grant select on table public.app_stats to anon, authenticated;

-- Чтобы updated_at обновлялся сам при правке
create or replace function public.app_stats_touch()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists app_stats_touch on public.app_stats;
create trigger app_stats_touch before update on public.app_stats
  for each row execute function public.app_stats_touch();
