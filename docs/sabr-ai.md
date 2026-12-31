# Dos Ai — как включить сервер и GigaChat (Cloud.ru) / Grok / DeepSeek

Dos Ai в приложении всегда ходит на сервер (`sabr-chat`).
Разметку объявлений Dos Ai не делает: метки `ai_*` пишет другой агент.
В чат уходит весь разговор (до 40 реплик) и уже показанные объявления,
чтобы короткие «это», «второе», «а дешевле» понимались по контексту.
Сначала агент решает: просто ответить или искать. Приветствие и обычный
разговор идут без карточек; объявления показываются, только когда человек
что-то ищет или уточняет прошлый поиск.
Модель подключается секретом edge-функций и выбором в админке,
без переписывания экрана. Ключи **не** класть во Flutter.

## Порядок моделей

1. **GigaChat** (Cloud.ru OpenAI-compatible) — если есть `CLOUDRU_API_KEY`.
2. **Grok** — если есть `GROK_API_KEY` или `XAI_API_KEY`.
3. **DeepSeek** — если есть `DEEPSEEK_API_KEY`.
4. **Правила без нейросети** — если никто не ответил. Карточки человек всё
   равно видит (`"provider": "rules"`).

Если первая модель молчит 5 секунд, параллельно спрашиваем запасную: чей ответ
пришёл раньше, тот и берём. Весь вызов — не дольше 24 секунд. Поиск — это два
вызова модели (понять запрос; отобрать карточки и написать ответ), разговор — один.

Правила без сети (`_shared/sabr_rules.ts`): цены в рублях, прошедшие поездки,
«предлагают / ищут», районы. Тесты: `node --test tools/sabr_chat.test.mjs`.

Принудительно:

- секрет `SABR_LLM=gigachat|grok|deepseek|auto|stub`, или
- админка: `admin-content` → `set_llm_settings` (пишет в `sabr_config.llm_settings`).

Админка побеждает секрет `SABR_LLM`, если в `llm_settings.provider` не `auto`.

## Что лежит в репозитории

| Файл | Зачем |
| --- | --- |
| `supabase/sabr_ai.sql` | Колонки разметки, районы, `sabr_search`, журнал |
| `supabase/sabr_ai_gigachat.sql` | Патч: `gigachat` в журнале + `llm_settings` |
| `supabase/sabr_ai_no_parse.sql` | Снимает триггер авторазметки Dos Ai |
| `supabase/functions/sabr-parse` | Старая разметка, Dos Ai её не вызывает |
| `supabase/functions/sabr-chat` | Чат: понял запрос → поиск → текст + карточки |
| `supabase/functions/_shared/llm.ts` | Cloud.ru GigaChat / Grok / DeepSeek / заглушка |
| `supabase/functions/admin-content` | `get_llm_settings` / `set_llm_settings` |
| `lib/sabr_ai/` | Экран. Сервер включён по умолчанию |

## Порядок включения (делает владелец)

### 1. SQL

В Supabase → SQL Editor выполнить `supabase/sabr_ai.sql`.
Если база уже была — достаточно `supabase/sabr_ai_gigachat.sql`.
Чтобы Dos Ai не размечал объявления: `supabase/sabr_ai_no_parse.sql`.

### 2. Edge-функции

Выложить `sabr-chat`, `admin-content` и `_shared`.
`sabr-parse` для чата Dos Ai не нужен.

Секреты для **sabr-chat** (Supabase secrets / VDS `.env` functions):

| Секрет | Нужен? | Что это |
| --- | --- | --- |
| `CLOUDRU_API_KEY` | да для GigaChat | Bearer-ключ Cloud.ru Foundation Models |
| `GIGACHAT_MODEL` | нет | По умолчанию `GigaChat/GigaChat-4-708B-A41` |
| `GROK_API_KEY` или `XAI_API_KEY` | запасной | Ключ с https://console.x.ai |
| `GROK_MODEL` | нет | По умолчанию `grok-4.7` |
| `DEEPSEEK_API_KEY` | позже | Запасной |
| `SABR_LLM` | нет | `auto` по умолчанию |
| `SUPABASE_URL` | да | Обычно уже есть |
| `SUPABASE_SERVICE_ROLE_KEY` | да | Обычно уже есть |

Эндпоинт GigaChat: `POST https://foundation-models.api.cloud.ru/v1/chat/completions`  
`Authorization: Bearer $CLOUDRU_API_KEY`. OAuth / GigaChat Studio **не используются**.

Проверка чата:

```bash
curl -X POST "$FUNCTIONS_URL/sabr-chat" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"message":"квартира керек","locale":"ru"}'
```

В ответе должно быть `"provider": "gigachat"` (если ключ стоит и выбран auto/gigachat).

### 3. Переключение в админке (позже UI)

```bash
curl -X POST "$FUNCTIONS_URL/admin-content" \
  -H "x-admin-key: $BROADCAST_ADMIN_KEY" \
  -H "Content-Type: application/json" \
  -d '{"action":"set_llm_settings","llm_provider":"gigachat","llm_model":"GigaChat/GigaChat-4-708B-A41"}'
```

Другие значения `llm_provider`: `auto` | `gigachat` | `grok` | `deepseek` | `stub`.

### 4. Приложение

Серверный Dos Ai включён по умолчанию. Обычная сборка уже ходит в `sabr-chat`.
Выключить можно только так: `--dart-define=EKB_SABR_SERVER=false`.
Если сервер недоступен, чат показывает, что помощник сейчас не работает.

## Откат

- Приложение: `EKB_SABR_SERVER=false` или `EKB_SABR_AI=false`.
- Админка: `set_llm_settings` с `llm_provider: stub`.
- Сервер: триггер разметки уже снят; функции можно оставить.
