-- GigaChat через Cloud.ru (CLOUDRU_API_KEY) + llm_settings для админки.
-- Безопасно накатывать поверх уже применённого sabr_ai.sql.

alter table public.sabr_query_log
  drop constraint if exists sabr_query_log_provider_check;

alter table public.sabr_query_log
  add constraint sabr_query_log_provider_check
  check (provider in ('stub', 'grok', 'deepseek', 'gigachat', 'on_device'));

insert into public.sabr_config (key, value) values
  ('llm_settings', jsonb_build_object(
    'provider', 'auto',
    'model', null
  ))
on conflict (key) do nothing;
