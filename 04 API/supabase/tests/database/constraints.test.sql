-- Prove table check constraints, partial unique index, storage bucket privacy,
-- and full launch-language coverage on seeded packs and assets.
begin;
select plan(20);

-- 1. remote_config rejects unknown keys
select throws_ok(
  $$insert into public.remote_config (platform, key, value) values ('ios', 'unknown_key', '{}'::jsonb)$$,
  '23514',
  null,
  'remote_config rejects unknown key'
);

-- 2. content_packs slug check
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, title) values ('Invalid_Slug', 'find_a_pair', 'free', '{"type":"none"}'::jsonb, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'content_packs rejects uppercase/underscore id'
);

-- 3. content_packs premium requires non-empty product_ids
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, product_ids, title) values ('bad-prem-null', 'find_a_pair', 'premium', '{"type":"none"}'::jsonb, null, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'premium pack rejects null product_ids'
);
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, product_ids, title) values ('bad-prem-empty', 'find_a_pair', 'premium', '{"type":"none"}'::jsonb, array[]::text[], '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'premium pack rejects empty product_ids'
);

-- 4. content_packs unlock check
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, title) values ('bad-unlock', 'find_a_pair', 'free', '{"type":"levelsCompleted","value":0}'::jsonb, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'levelsCompleted unlock requires value >= 1'
);
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, title) values ('bad-unlock-str', 'find_a_pair', 'free', '{"type":"levelsCompleted","value":"five"}'::jsonb, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'levelsCompleted unlock rejects non-numeric value cleanly'
);

-- 5. pack_versions allows only one is_current = true per pack
select throws_ok(
  $$insert into public.pack_versions (pack_id, version, is_current) values ('starter', 2, true)$$,
  '23505',
  null,
  'pack_versions partial unique index forbids two current versions'
);
select lives_ok(
  $$insert into public.pack_versions (pack_id, version, is_current) values ('starter', 2, false)$$,
  'pack_versions allows non-current version alongside current version'
);

-- 6. pack_assets sha256 and size_bytes checks
select throws_ok(
  $$insert into public.pack_assets (pack_id, version, asset_id, storage_path, sha256, size_bytes, accessibility_label)
    values ('starter', 1, 'bad-sha', 'starter/1/bad.png', 'not-a-sha256', 100, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'pack_assets rejects malformed sha256'
);
select throws_ok(
  $$insert into public.pack_assets (pack_id, version, asset_id, storage_path, sha256, size_bytes, accessibility_label)
    values ('starter', 1, 'neg-size', 'starter/1/neg.png', repeat('a', 64), -1, '{"en":"Bad"}'::jsonb)$$,
  '23514',
  null,
  'pack_assets rejects negative size_bytes'
);

-- 7. insight_submissions constraints (week format, metric/bin match, duplicate (nonce, metric))
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W99', 'activeDays', '1-2', gen_random_uuid())$$,
  '23514',
  null,
  'insight_submissions rejects invalid ISO week'
);
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W51', 'activeDays', '11+', gen_random_uuid())$$,
  '23514',
  null,
  'insight_submissions rejects findAPairLevels bin for activeDays metric'
);
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W51', 'findAPairLevels', '5-7', gen_random_uuid())$$,
  '23514',
  null,
  'insight_submissions rejects activeDays bin for findAPairLevels metric'
);

-- Idempotent retry constraint: duplicate (nonce, metric) rejected
insert into public.insight_submissions (week, metric, bin, nonce)
values ('2026-W51', 'activeDays', '1-2', '11111111-1111-4111-8111-111111111111');
select throws_ok(
  $$insert into public.insight_submissions (week, metric, bin, nonce) values ('2026-W51', 'activeDays', '3-4', '11111111-1111-4111-8111-111111111111')$$,
  '23505',
  null,
  'insight_submissions enforces unique (nonce, metric)'
);

-- 8. Private storage bucket content-packs exists
select is(
  (select public from storage.buckets where id = 'content-packs'),
  false,
  'content-packs storage bucket exists and is private'
);

-- 9. content_packs seasonal freeWindow check (KG-135)
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, product_ids, title, free_window_start, free_window_end)
    values ('bad-win-half', 'find_a_pair', 'premium', '{"type":"none"}'::jsonb, array['kidsgames.premium.monthly'], '{"en":"Bad"}'::jsonb, now(), null)$$,
  '23514',
  null,
  'content_packs rejects unpaired free_window_start'
);
select throws_ok(
  $$insert into public.content_packs (id, game, tier, unlock, product_ids, title, free_window_start, free_window_end)
    values ('bad-win-order', 'find_a_pair', 'premium', '{"type":"none"}'::jsonb, array['kidsgames.premium.monthly'], '{"en":"Bad"}'::jsonb, now(), now() - interval '1 hour')$$,
  '23514',
  null,
  'content_packs rejects free_window_end <= free_window_start'
);
select lives_ok(
  $$insert into public.content_packs (id, game, tier, unlock, product_ids, title, free_window_start, free_window_end)
    values ('good-win', 'find_a_pair', 'premium', '{"type":"none"}'::jsonb, array['kidsgames.premium.monthly'], '{"ru":"Хороший","en":"Good","es":"Bueno","fr":"Bon","de":"Gut","pt":"Bom"}'::jsonb, now(), now() + interval '7 days')$$,
  'content_packs accepts valid seasonal free_window'
);

-- 10. Every seeded pack title and every seeded asset accessibility_label covers all 6 launch languages
select is(
  (
    select count(*)::int
    from public.content_packs
    where not (title ?& array['ru', 'en', 'es', 'fr', 'de', 'pt'])
  ),
  0,
  'every seeded pack title has all 6 launch languages'
);
select is(
  (
    select count(*)::int
    from public.pack_assets
    where not (accessibility_label ?& array['ru', 'en', 'es', 'fr', 'de', 'pt'])
  ),
  0,
  'every seeded asset accessibility_label has all 6 launch languages'
);

select * from finish();
rollback;
