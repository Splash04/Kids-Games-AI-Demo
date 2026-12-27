-- Prove insight_band() math, empty-cohort handling, error handling, and seeded cohort count.
begin;
select plan(9);

-- 1. Empty week returns cohort_size = 0 and upper_share = 0.0
select results_eq(
  $$select cohort_size, upper_share from public.insight_band('activeDays', '2020-W01', '3-4')$$,
  $$values (0::bigint, 0.0::double precision)$$,
  'empty cohort returns (0, 0.0)'
);

-- 2. Insert a deterministic 10-row cohort for activeDays in 2025-W10:
--    '0': 2, '1-2': 3, '3-4': 4, '5-7': 1  (total = 10)
insert into public.insight_submissions (week, metric, bin, nonce)
select '2025-W10', 'activeDays',
  case
    when g <= 2 then '0'
    when g <= 5 then '1-2'
    when g <= 9 then '3-4'
    else '5-7'
  end,
  md5('test-ad-' || g::text)::uuid
from generate_series(1, 10) as g;

-- bin '5-7': (0 strictly higher + 0.5 * 1) / 10 = 0.05
select results_eq(
  $$select cohort_size, round(upper_share::numeric, 4) from public.insight_band('activeDays', '2025-W10', '5-7')$$,
  $$values (10::bigint, 0.0500::numeric)$$,
  'activeDays top bin share = 0.05'
);

-- bin '3-4': (1 strictly higher + 0.5 * 4) / 10 = 0.30
select results_eq(
  $$select cohort_size, round(upper_share::numeric, 4) from public.insight_band('activeDays', '2025-W10', '3-4')$$,
  $$values (10::bigint, 0.3000::numeric)$$,
  'activeDays bin 3-4 share = 0.30'
);

-- bin '0': (8 strictly higher + 0.5 * 2) / 10 = 0.90
select results_eq(
  $$select cohort_size, round(upper_share::numeric, 4) from public.insight_band('activeDays', '2025-W10', '0')$$,
  $$values (10::bigint, 0.9000::numeric)$$,
  'activeDays lowest bin share = 0.90'
);

-- 3. Insert a deterministic 8-row cohort for findAPairLevels in 2025-W11:
--    '0': 1, '1-2': 1, '3-5': 2, '6-10': 2, '11+': 2  (total = 8)
insert into public.insight_submissions (week, metric, bin, nonce)
select '2025-W11', 'findAPairLevels',
  case
    when g = 1 then '0'
    when g = 2 then '1-2'
    when g <= 4 then '3-5'
    when g <= 6 then '6-10'
    else '11+'
  end,
  md5('test-pl-' || g::text)::uuid
from generate_series(1, 8) as g;

-- bin '6-10': (2 strictly higher + 0.5 * 2) / 8 = 0.375
select results_eq(
  $$select cohort_size, round(upper_share::numeric, 4) from public.insight_band('findAPairLevels', '2025-W11', '6-10')$$,
  $$values (8::bigint, 0.3750::numeric)$$,
  'findAPairLevels bin 6-10 share = 0.375'
);

-- bin '11+': (0 strictly higher + 0.5 * 2) / 8 = 0.125
select results_eq(
  $$select cohort_size, round(upper_share::numeric, 4) from public.insight_band('findAPairLevels', '2025-W11', '11+')$$,
  $$values (8::bigint, 0.1250::numeric)$$,
  'findAPairLevels bin 11+ share = 0.125'
);

-- 4. Reject unknown metric / invalid bin for metric
select throws_ok(
  $$select * from public.insight_band('unknown', '2025-W10', '0')$$,
  '22023',
  null,
  'insight_band rejects unknown metric'
);
select throws_ok(
  $$select * from public.insight_band('activeDays', '2025-W10', '11+')$$,
  '22023',
  null,
  'insight_band rejects mismatched bin for activeDays'
);

-- 5. Seeded current-week cohort has 150 activeDays rows
select is(
  (select cohort_size from public.insight_band('activeDays', to_char(current_date, 'IYYY-"W"IW'), '3-4')),
  150::bigint,
  'seeded current-week activeDays cohort has 150 rows'
);

select * from finish();
rollback;
