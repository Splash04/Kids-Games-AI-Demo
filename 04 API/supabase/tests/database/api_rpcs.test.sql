-- Prove list_published_packs() and prune_insight_submissions() behavior, bounds, and access control.
begin;
select plan(12);

-- 1. anon and authenticated cannot execute either RPC
set local role anon;
select throws_ok(
  $$select * from public.list_published_packs('find_a_pair')$$,
  '42501',
  null,
  'anon cannot execute list_published_packs'
);
select throws_ok(
  $$select public.prune_insight_submissions(current_date - 56, 10)$$,
  '42501',
  null,
  'anon cannot execute prune_insight_submissions'
);
reset role;

set local role authenticated;
select throws_ok(
  $$select * from public.list_published_packs('find_a_pair')$$,
  '42501',
  null,
  'authenticated cannot execute list_published_packs'
);
select throws_ok(
  $$select public.prune_insight_submissions(current_date - 56, 10)$$,
  '42501',
  null,
  'authenticated cannot execute prune_insight_submissions'
);
reset role;

-- 2. Add a non-current version asset to starter and an unpublished pack; neither affects list_published_packs
insert into public.pack_versions (pack_id, version, is_current)
values ('starter', 2, false);

insert into public.pack_assets (pack_id, version, asset_id, storage_path, sha256, size_bytes, accessibility_label)
values ('starter', 2, 'old-bear', 'starter/2/old-bear.png', repeat('b', 64), 99999, '{"en":"Old"}'::jsonb);

insert into public.content_packs (id, game, tier, unlock, title, sort, published)
values ('hidden-pack', 'find_a_pair', 'free', '{"type":"none"}'::jsonb, '{"en":"Hidden"}'::jsonb, 99, false);

insert into public.pack_versions (pack_id, version, is_current)
values ('hidden-pack', 1, true);

set local role service_role;
select is(
  (select count(*)::int from public.list_published_packs('find_a_pair')),
  3,
  'list_published_packs returns only published packs'
);
select results_eq(
  $$select current_version, asset_count from public.list_published_packs('find_a_pair') where id = 'starter'$$,
  $$values (1::int, 4::bigint)$$,
  'list_published_packs counts only current version assets for starter'
);
select is(
  (select size_bytes from public.list_published_packs('find_a_pair') where id = 'starter'),
  (select sum(size_bytes)::bigint from public.pack_assets where pack_id = 'starter' and version = 1),
  'list_published_packs sums only current version size_bytes for starter'
);
reset role;

-- 3. Insert 5 expired insight rows and verify bounded deletion respects p_limit and cutoff
insert into public.insight_submissions (week, metric, bin, nonce, received_on)
select
  '2025-W01',
  'activeDays',
  '1-2',
  md5('test-prune-' || g::text)::uuid,
  date '2025-01-01' + (g - 1)
from generate_series(1, 5) as g;

set local role service_role;
select throws_ok(
  $$select public.prune_insight_submissions(date '2025-02-01', 0)$$,
  '22023',
  null,
  'prune_insight_submissions rejects p_limit < 1'
);
select throws_ok(
  $$select public.prune_insight_submissions(date '2025-02-01', 10001)$$,
  '22023',
  null,
  'prune_insight_submissions rejects p_limit > 10000'
);
select is(
  public.prune_insight_submissions(date '2025-02-01', 2),
  2,
  'prune_insight_submissions deletes at most p_limit rows'
);
select is(
  (select count(*)::int from public.insight_submissions where week = '2025-W01'),
  3,
  'three expired rows remain after bounded delete of 2'
);
select is(
  public.prune_insight_submissions(date '2025-02-01', 500),
  3,
  'second bounded call deletes remaining 3 expired rows without touching recent rows'
);
reset role;

select * from finish();
rollback;
