-- Remote configuration key/value store (iOS platform defaults and feature flags).
-- RLS is enabled with no anon/authenticated policies; only Edge Functions (service_role) access it.

create table public.remote_config (
  platform text not null,
  key text not null,
  value jsonb not null,
  updated_at timestamptz not null default now(),
  constraint remote_config_pkey primary key (platform, key),
  constraint remote_config_key_check check (
    key in (
      'minimum_supported_version',
      'ttl_seconds',
      'features',
      'games'
    )
  )
);

alter table public.remote_config enable row level security;

revoke all on table public.remote_config from anon, authenticated;
grant select, insert, update, delete on table public.remote_config to service_role;
