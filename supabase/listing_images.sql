-- Несколько фото в объявлении (до 5).
-- Обложка остаётся в listings.img (её показывают лента, поиск, карточки),
-- все фото по порядку (обложка первой) — в listings.images.
-- Колонка необязательная: старые объявления и старые версии приложения
-- продолжают работать только с img.
-- Права и RLS наследуются от таблицы listings (владелец меняет свои строки).

alter table public.listings
  add column if not exists images text[];

-- Не больше 5 фото на объявление.
alter table public.listings
  drop constraint if exists listings_images_max5;
alter table public.listings
  add constraint listings_images_max5
  check (images is null or cardinality(images) <= 5);

-- Совместимость со старыми версиями приложения: они меняют только img и
-- не трогают images. Тогда старая обложка оставалась бы в images и снова
-- показывалась вторым фото. Триггер ставит новую обложку первой, а если
-- обложку удалили — сбрасывает images (как было до нескольких фото).
-- Новое приложение меняет img и images вместе — триггер его не трогает.
create or replace function public.listings_sync_images()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.img is distinct from old.img
     and new.images is not distinct from old.images
     and old.images is not null then
    if coalesce(new.img, '') = '' then
      new.images := null;
    else
      new.images := array[new.img] || array_remove(old.images[2:], new.img);
    end if;
  end if;
  return new;
end
$$;

drop trigger if exists listings_sync_images_trigger on public.listings;
create trigger listings_sync_images_trigger
  before update of img on public.listings
  for each row execute function public.listings_sync_images();

-- После применения: в lib/services/listing_photos.dart поставить
-- defaultValue у kMultiPhotoEnabled на true и выпустить обновление.
