-- Anonymous opt-in weekly binned parent insights, cohort band function, and 8-week retention job.
-- No IP addresses, no device/user IDs, and no timestamps finer than a day.

create table public.insight_submissions (
  week text not null,
  metric text not null,
  bin text not null,
  nonce uuid not null,
  received_on date not null default current_date,
  constraint insight_submissions_pkey primary key (nonce, metric),
  constraint insight_submissions_week_check check (
    week ~ '^[0-9]{4}-W(0[1-9]|[1-4][0-9]|5[0-3])$'
  ),
  constraint insight_submissions_metric_bin_check check (
    (metric = 'activeDays' and bin in ('0', '1-2', '3-4', '5-7'))
    or (metric = 'findAPairLevels' and bin in ('0', '1-2', '3-5', '6-10', '11+'))
  )
);

create index insight_submissions_metric_week_idx
  on public.insight_submissions (metric, week);

create index insight_submissions_received_on_idx
  on public.insight_submissions (received_on);

alter table public.insight_submissions enable row level security;

revoke all on table public.insight_submissions from anon, authenticated;
grant select, insert, update, delete on table public.insight_submissions to service_role;

-- Returns total cohort size and mid-rank upper-tail share:
-- (count in strictly higher bins + 0.5 * count in same bin) / cohort_size.
-- Band thresholds are applied in TypeScript so they stay unit-testable.
create or replace function public.insight_band(
  p_metric text,
  p_week text,
  p_bin text
)
returns table (
  cohort_size bigint,
  upper_share double precision
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_target_rank int;
begin
  if p_metric = 'activeDays' then
    v_target_rank := case p_bin
      when '0' then 0
      when '1-2' then 1
      when '3-4' then 2
      when '5-7' then 3
      else null
    end;
  elsif p_metric = 'findAPairLevels' then
    v_target_rank := case p_bin
      when '0' then 0
      when '1-2' then 1
      when '3-5' then 2
      when '6-10' then 3
      when '11+' then 4
      else null
    end;
  else
    raise exception 'invalid metric: %', p_metric
      using errcode = '22023';
  end if;

  if v_target_rank is null then
    raise exception 'invalid bin % for metric %', p_bin, p_metric
      using errcode = '22023';
  end if;

  return query
  with ranked as (
    select
      case
        when s.metric = 'activeDays' then
          case s.bin
            when '0' then 0
            when '1-2' then 1
            when '3-4' then 2
            when '5-7' then 3
          end
        when s.metric = 'findAPairLevels' then
          case s.bin
            when '0' then 0
            when '1-2' then 1
            when '3-5' then 2
            when '6-10' then 3
            when '11+' then 4
          end
      end as bin_rank
    from public.insight_submissions s
    where s.metric = p_metric
      and s.week = p_week
  )
  select
    count(*)::bigint as cohort_size,
    case
      when count(*) = 0 then 0.0::double precision
      else (
        count(*) filter (where bin_rank > v_target_rank)::double precision
        + 0.5 * count(*) filter (where bin_rank = v_target_rank)::double precision
      ) / count(*)::double precision
    end as upper_share
  from ranked;
end;
$$;

revoke all on function public.insight_band(text, text, text) from public, anon, authenticated;
grant execute on function public.insight_band(text, text, text) to service_role;

-- Schedule daily 8-week (56-day) retention purge when pg_cron is available.
-- When pg_cron is unavailable (some local setups), the insights Edge Function performs the same bounded delete on submit.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    begin
      create extension if not exists pg_cron;
      perform cron.unschedule('prune-insight-submissions')
      where exists (
        select 1 from cron.job where jobname = 'prune-insight-submissions'
      );
      perform cron.schedule(
        'prune-insight-submissions',
        '15 3 * * *',
        $cmd$delete from public.insight_submissions where received_on < current_date - interval '56 days'$cmd$
      );
    exception when others then
      raise notice 'pg_cron retention job skipped (%). Edge Function fallback handles retention.', sqlerrm;
    end;
  else
    raise notice 'pg_cron extension not available; Edge Function fallback handles 8-week retention.';
  end if;
end;
$$;
