-- Home screen tile counters in one request instead of one per tile.
-- Counts listings in each root category together with its direct
-- subcategories (same rule as the app used before: category_id in
-- {root, children with parent_id1 = root}).
-- SECURITY INVOKER: row-level security on listings applies exactly as it
-- does for the old per-tile count queries.

create or replace function public.category_root_counts(root_ids integer[])
returns table (root_id integer, cnt bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select r.id as root_id, count(l.id) as cnt
  from unnest(root_ids) as r(id)
  left join public.categories c
    on c.id1 = r.id or c.parent_id1 = r.id
  left join public.listings l
    on l.category_id = c.id1
  group by r.id;
$$;

grant execute on function public.category_root_counts(integer[]) to anon, authenticated;
