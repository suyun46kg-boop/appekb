# Страница объявления для «Поделиться» — ekbkyrgyz.site/l/<id>

Когда человек делится объявлением, в сообщение уходит ссылка
`https://ekbkyrgyz.site/l/<id>`. Эта папка — то, что должно лежать на сайте.

## Что делает страница `l/index.html`
- Берёт id из адреса и читает объявление из Supabase на этом же домене
  (`/rest/v1/listings`, публичный anon-ключ, только чтение).
- Показывает фото (листаются; работает и с будущей колонкой `images`) и видео, если оно есть в `listings.video`,
  название, цену (целыми рублями, без строки, если цены нет), город, дату,
  описание. **Телефона на странице нет** — связаться можно только в приложении.
- Кнопки: «Открыть в приложении» (ekbkyrgyzdar://…/l/<id>), Google Play,
  App Store. Языки: кыргызский и русский, переключатель вверху.
- Если объявление удалено или снято — «Объявление не найдено» и ссылки на
  магазины.

## Установка на VDS (nginx)
1. Скопировать папку `site/l/` на сервер, например в `/var/www/ekbkg-site/l/`.
2. В блок `server { ... }` домена ekbkyrgyz.site добавить **выше** правил,
   которые проксируют запросы в Supabase:

   ```nginx
   location ^~ /l/ {
       root /var/www/ekbkg-site;
       try_files /l/index.html =404;
       add_header Cache-Control "no-cache";
   }
   ```
   Если в `server {}` уже есть свои `add_header` (например, HSTS), повторите
   их внутри этого `location`: по правилам nginx при своём `add_header` в
   location заголовки уровня server в нём не наследуются.
3. `nginx -t && systemctl reload nginx`.
4. Проверить: открыть в браузере телефона `https://ekbkyrgyz.site/l/<id любого объявления>`.

## Включить в приложении
Когда страница открывается: в `lib/services/share_links.dart` поставить
`kListingLinksLive = true` и выпустить обновление. До этого «Поделиться»
отправляет ссылку на скачивание `ekbkyrgyz.site/app`, как сейчас.

## «Отправьте 5 друзьям» (поднятие объявления)
Отправка засчитывается в приложении: автор нажал «Поделиться», выбрал
мессенджер и пробыл там 5+ секунд (`record_listing_share_tap`,
`supabase/listing_boost.sql` — уже применён). Открытия ссылки друзьями не
считаются. После 5 отправок объявление поднимается и на `boost_pin_days`
(3 дня) попадает в «Топ» (`listing_pins`).
1. Выложить функции: `python tools/deploy_functions.py notify-new-listing admin-content`
   (нужен `SSH_PASS`; уже выложены).
2. Включить в админке (`set_boost_settings`, `boost_enabled = true`) — без
   выпуска обновления.

## Чтобы ссылка открывалась сразу в приложении (по желанию)
Без этого шага ссылка открывает страницу в браузере, а там есть кнопка
«Открыть в приложении» — всё работает.

- **Android:** в Play Console → «Целостность приложения» → «Подписание
  приложения» скопировать SHA-256 ключа подписи, вставить в
  `.well-known/assetlinks.json.example`, переименовать в `assetlinks.json` и
  положить на сайт по адресу `https://ekbkyrgyz.site/.well-known/assetlinks.json`.
  В приложении всё уже готово (intent-filter в AndroidManifest).
  Весь домен проксируется в Supabase (Kong), поэтому файлу нужен свой блок
  в nginx, рядом с блоком `/l/`:

  ```nginx
  location = /.well-known/assetlinks.json {
      root /var/www/ekbkg-site;
  }
  ```
  Файл класть в `/var/www/ekbkg-site/.well-known/assetlinks.json`.
- **iOS:** нужно включить Associated Domains в аккаунте разработчика (команда
  Egor CHernyshov), добавить `applinks:ekbkyrgyz.site` в `Runner.entitlements` и
  выложить `apple-app-site-association`. Это делается отдельно — без включённой
  возможности в аккаунте сборка не подпишется, поэтому сейчас не добавлено.
