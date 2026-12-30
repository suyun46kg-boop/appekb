-- Одно видео к объявлению (категория Авто в приложении).
-- Обложка ленты остаётся в listings.img / listings.images.
-- Колонка необязательная: старые объявления и старые версии приложения
-- продолжают работать без неё.
-- Колонка применена на сервере. В lib/services/listing_video.dart
-- kListingVideoEnabled включён.

alter table public.listings
  add column if not exists video text;

-- Ролик в приложении ограничен 40 МБ. Если у бакета images лимит ниже
-- 50 МБ, загрузка оборвётся на сервере. Безлимитный бакет (NULL) не трогаем.
update storage.buckets
   set file_size_limit = 52428800
 where id = 'images'
   and file_size_limit is not null
   and file_size_limit < 52428800;
