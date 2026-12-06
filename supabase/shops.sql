-- Магазины и услуги на главной (лента вместо баннеров).
-- Применить один раз. Добавлять магазины и товары — через панель Supabase
-- (Table Editor) или SQL. Приложение только читает эти таблицы.

create table if not exists public.shops (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,                 -- «Азия»
  kind        text not null default '',      -- «Продукты из Кыргызстана», «Салон красоты»
  type        text not null default 'shop'   -- 'shop' — товары и доставка, 'service' — запись
              check (type in ('shop', 'service')),
  color       text not null default '#2F55E4', -- цвет логотипа-заглушки и шапки
  logo_url    text not null default '',      -- квадратный логотип (можно из Storage)
  whatsapp    text not null default '',      -- куда уходят заказы и записи
  phone       text not null default '',      -- для кнопки «Позвонить»
  note        text not null default '',      -- «Доставка завтра», «Запись каждый день»
  sort_order  int  not null default 0,       -- порядок в ленте (меньше — левее)
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

create table if not exists public.shop_products (
  id          uuid primary key default gen_random_uuid(),
  shop_id     uuid not null references public.shops(id) on delete cascade,
  category    text not null default '',      -- «Молочное», «Мясо и колбасы»…
  name        text not null,
  weight      text not null default '',      -- «500 г», «1 л»
  price       int  not null check (price >= 0), -- целые рубли
  img         text not null default '',
  sort_order  int  not null default 0,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

create index if not exists shop_products_shop_idx
  on public.shop_products (shop_id, sort_order);

-- Читать могут все (и гости); менять — только из панели (service role).
alter table public.shops enable row level security;
alter table public.shop_products enable row level security;

drop policy if exists shops_read on public.shops;
create policy shops_read on public.shops
  for select to anon, authenticated
  using (is_active);

drop policy if exists shop_products_read on public.shop_products;
create policy shop_products_read on public.shop_products
  for select to anon, authenticated
  using (is_active);

grant select on public.shops, public.shop_products to anon, authenticated;

-- Пример (удалите или поменяйте на настоящие данные):
-- insert into public.shops (name, kind, type, color, whatsapp, phone, note, sort_order)
-- values ('Азия', 'Продукты из Кыргызстана', 'shop', '#D9822B',
--         '+79000000000', '+79000000000', 'Доставка завтра', 1);
-- insert into public.shop_products (shop_id, category, name, weight, price, sort_order)
-- select id, 'Молочное', 'Курут ошский', '200 г', 290, 1 from public.shops where name = 'Азия';

-- После применения и добавления магазинов: в lib/services/shops_service.dart
-- поменять defaultValue у kShopsEnabled на true и выпустить обновление.
