-- KG-134: parent-consented feedback delivery, 365-day retention, and strict RLS.
-- Device info is strictly limited to optional app_version and os_version.
-- No IP addresses, user agents, device models, or user/child IDs are stored.

create table public.parent_feedback (
  feedback_id uuid primary key,
  feedback_type text not null,
  title text not null,
  message text not null,
  app_version text null,
  os_version text null,
  consented boolean not null,
  received_on date not null default current_date,
  constraint parent_feedback_type_check check (
    feedback_type in ('bug_report', 'feature_request', 'general')
  ),
  constraint parent_feedback_title_check check (
    char_length(title) between 1 and 200
  ),
  constraint parent_feedback_message_check check (
    char_length(message) between 1 and 4000
  ),
  constraint parent_feedback_app_version_check check (
    app_version is null or char_length(app_version) between 1 and 32
  ),
  constraint parent_feedback_os_version_check check (
    os_version is null or char_length(os_version) between 1 and 32
  ),
  constraint parent_feedback_consented_check check (consented = true)
);

create index parent_feedback_received_on_idx
  on public.parent_feedback (received_on);

alter table public.parent_feedback enable row level security;

revoke all on table public.parent_feedback from anon, authenticated;
grant select, insert, delete on table public.parent_feedback to service_role;

create or replace function public.prune_parent_feedback(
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
    select f.feedback_id
    from public.parent_feedback f
    where f.received_on < p_cutoff
    order by f.received_on asc
    limit p_limit
  )
  delete from public.parent_feedback f
  using doomed d
  where f.feedback_id = d.feedback_id;

  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.prune_parent_feedback(date, int) from public, anon, authenticated;
grant execute on function public.prune_parent_feedback(date, int) to service_role;

-- Schedule daily 365-day retention purge when pg_cron is available.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    begin
      create extension if not exists pg_cron;
      perform cron.unschedule('prune-parent-feedback')
      where exists (
        select 1 from cron.job where jobname = 'prune-parent-feedback'
      );
      perform cron.schedule(
        'prune-parent-feedback',
        '30 3 * * *',
        $cmd$delete from public.parent_feedback where received_on < current_date - interval '365 days'$cmd$
      );
    exception when others then
      raise notice 'pg_cron feedback retention job skipped (%). Edge Function fallback handles retention.', sqlerrm;
    end;
  else
    raise notice 'pg_cron extension not available; Edge Function fallback handles 365-day feedback retention.';
  end if;
end;
$$;
