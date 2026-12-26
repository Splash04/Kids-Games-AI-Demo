-- Prove RLS is enabled on every API table, no anon/authenticated policies exist,
-- and anon/authenticated roles are denied access on every table and insight_band().
begin;
select plan(32);

-- 1. RLS enabled on all five tables
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'remote_config'),
  'RLS enabled on remote_config'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'content_packs'),
  'RLS enabled on content_packs'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'pack_versions'),
  'RLS enabled on pack_versions'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'pack_assets'),
  'RLS enabled on pack_assets'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'insight_submissions'),
  'RLS enabled on insight_submissions'
);
select ok(
  (select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'parent_feedback'),
  'RLS enabled on parent_feedback'
);

-- 2. Zero RLS policies for anon or authenticated on public tables
select is(
  (select count(*)::int from pg_policies where schemaname = 'public' and ('anon' = any(roles) or 'authenticated' = any(roles))),
  0,
  'no anon or authenticated policies on public tables'
);

-- 3. Zero storage.objects policies allowing anon or authenticated access to content-packs
select is(
  (
    select count(*)::int
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and ('anon' = any(roles) or 'authenticated' = any(roles) or 'public' = any(roles))
      and coalesce(qual, '') || coalesce(with_check, '') ilike '%content-packs%'
  ),
  0,
  'no anon/authenticated/public storage policies for content-packs'
);

-- 4. anon role denied SELECT and INSERT on every table, and EXECUTE on insight_band
set local role anon;

select throws_ok('select count(*) from public.remote_config', '42501', null, 'anon cannot select remote_config');
select throws_ok('select count(*) from public.content_packs', '42501', null, 'anon cannot select content_packs');
select throws_ok('select count(*) from public.pack_versions', '42501', null, 'anon cannot select pack_versions');
select throws_ok('select count(*) from public.pack_assets', '42501', null, 'anon cannot select pack_assets');
select throws_ok('select count(*) from public.insight_submissions', '42501', null, 'anon cannot select insight_submissions');
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W51', 'activeDays', '1-2', gen_random_uuid())$$,
  '42501',
  null,
  'anon cannot insert insight_submissions'
);
select throws_ok(
  $$select * from public.insight_band('activeDays', '2026-W51', '1-2')$$,
  '42501',
  null,
  'anon cannot execute insight_band'
);
select throws_ok('select count(*) from public.parent_feedback', '42501', null, 'anon cannot select parent_feedback');
select throws_ok(
  $$select public.prune_parent_feedback(current_date - 365, 10)$$,
  '42501',
  null,
  'anon cannot execute prune_parent_feedback'
);

reset role;

-- 5. authenticated role denied SELECT and INSERT on every table, and EXECUTE on insight_band
set local role authenticated;

select throws_ok('select count(*) from public.remote_config', '42501', null, 'authenticated cannot select remote_config');
select throws_ok('select count(*) from public.content_packs', '42501', null, 'authenticated cannot select content_packs');
select throws_ok('select count(*) from public.pack_versions', '42501', null, 'authenticated cannot select pack_versions');
select throws_ok('select count(*) from public.pack_assets', '42501', null, 'authenticated cannot select pack_assets');
select throws_ok('select count(*) from public.insight_submissions', '42501', null, 'authenticated cannot select insight_submissions');
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W51', 'activeDays', '1-2', gen_random_uuid())$$,
  '42501',
  null,
  'authenticated cannot insert insight_submissions'
);
select throws_ok(
  $$select * from public.insight_band('activeDays', '2026-W51', '1-2')$$,
  '42501',
  null,
  'authenticated cannot execute insight_band'
);
select throws_ok('select count(*) from public.parent_feedback', '42501', null, 'authenticated cannot select parent_feedback');
select throws_ok(
  $$select public.prune_parent_feedback(current_date - 365, 10)$$,
  '42501',
  null,
  'authenticated cannot execute prune_parent_feedback'
);

reset role;

-- 6. service_role can read all five seeded tables and execute insight_band
set local role service_role;

select ok((select count(*) > 0 from public.remote_config), 'service_role reads remote_config');
select ok((select count(*) = 3 from public.content_packs), 'service_role reads 3 seeded content_packs');
select ok((select count(*) = 3 from public.pack_versions), 'service_role reads 3 seeded pack_versions');
select ok((select count(*) = 20 from public.pack_assets), 'service_role reads 20 seeded pack_assets');
select ok((select count(*) = 300 from public.insight_submissions), 'service_role reads 300 seeded insight_submissions');
select lives_ok(
  $$select * from public.insight_band('activeDays', to_char(current_date, 'IYYY-"W"IW'), '3-4')$$,
  'service_role executes insight_band'
);

reset role;

select * from finish();
rollback;
