-- Dos Ai больше не размечает объявления.
-- Метки ai_* пишет другой агент. Чат sabr-chat только читает их.
-- Безопасно выполнять повторно.

drop trigger if exists notify_sabr_parse_trigger on public.listings;
drop function if exists public.notify_sabr_parse();
