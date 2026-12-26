-- KG-135: optional seasonal free-access window [start, end) on content_packs.
-- Server clock enforces availability; installed packs remain playable offline after expiry.

alter table public.content_packs
  add column free_window_start timestamptz null,
  add column free_window_end timestamptz null,
  add constraint content_packs_free_window_check check (
    (free_window_start is null) = (free_window_end is null)
    and (free_window_start is null or free_window_end > free_window_start)
  );

drop function if exists public.list_published_packs(text);

create function public.list_published_packs(p_game text)
returns table (
  id text,
  game text,
  tier text,
  unlock jsonb,
  product_ids text[],
  title jsonb,
  sort int,
  published boolean,
  free_window_start timestamptz,
  free_window_end timestamptz,
  current_version int,
  asset_count bigint,
  size_bytes bigint
)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    p.id,
    p.game,
    p.tier,
    p.unlock,
    p.product_ids,
    p.title,
    p.sort,
    p.published,
    p.free_window_start,
    p.free_window_end,
    v.version as current_version,
    count(a.asset_id)::bigint as asset_count,
    coalesce(sum(a.size_bytes), 0)::bigint as size_bytes
  from public.content_packs p
  inner join public.pack_versions v
    on v.pack_id = p.id
    and v.is_current = true
  left join public.pack_assets a
    on a.pack_id = v.pack_id
    and a.version = v.version
  where p.game = p_game
    and p.published = true
  group by
    p.id,
    p.game,
    p.tier,
    p.unlock,
    p.product_ids,
    p.title,
    p.sort,
    p.published,
    p.free_window_start,
    p.free_window_end,
    v.version
  order by p.sort asc, p.id asc;
$$;

revoke all on function public.list_published_packs(text) from public, anon, authenticated;
grant execute on function public.list_published_packs(text) to service_role;
