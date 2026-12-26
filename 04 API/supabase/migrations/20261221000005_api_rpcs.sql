-- Single-round-trip published pack catalog RPC and bounded insight retention purge RPC.
-- Both RPCs run as security invoker with locked search_path and are restricted to service_role.

create or replace function public.list_published_packs(p_game text)
returns table (
  id text,
  game text,
  tier text,
  unlock jsonb,
  product_ids text[],
  title jsonb,
  sort int,
  published boolean,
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
  group by p.id, p.game, p.tier, p.unlock, p.product_ids, p.title, p.sort, p.published, v.version
  order by p.sort asc, p.id asc;
$$;

revoke all on function public.list_published_packs(text) from public, anon, authenticated;
grant execute on function public.list_published_packs(text) to service_role;

create or replace function public.prune_insight_submissions(
  p_cutoff date,
  p_limit int default 500
)
returns int
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_deleted int;
begin
  if p_limit is null or p_limit < 1 or p_limit > 10000 then
    raise exception 'p_limit must be between 1 and 10000'
      using errcode = '22023';
  end if;

  with doomed as (
    select s.nonce, s.metric
    from public.insight_submissions s
    where s.received_on < p_cutoff
    order by s.received_on asc
    limit p_limit
  )
  delete from public.insight_submissions s
  using doomed d
  where s.nonce = d.nonce
    and s.metric = d.metric;

  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.prune_insight_submissions(date, int) from public, anon, authenticated;
grant execute on function public.prune_insight_submissions(date, int) to service_role;
