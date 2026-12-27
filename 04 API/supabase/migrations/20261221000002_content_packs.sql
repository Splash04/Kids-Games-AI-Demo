-- Content pack catalog, version history, and asset manifest metadata.
-- RLS is enabled with no anon/authenticated policies; only Edge Functions (service_role) access these tables.

create table public.content_packs (
  id text primary key,
  game text not null,
  tier text not null,
  unlock jsonb not null,
  product_ids text[] null,
  title jsonb not null,
  sort int not null default 0,
  published boolean not null default false,
  constraint content_packs_id_slug_check check (
    id ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' and length(id) between 1 and 64
  ),
  constraint content_packs_game_check check (
    game in ('find_a_pair')
  ),
  constraint content_packs_tier_check check (
    tier in ('free', 'premium')
  ),
  constraint content_packs_premium_product_ids_check check (
    tier = 'free' or (product_ids is not null and cardinality(product_ids) > 0)
  ),
  constraint content_packs_unlock_check check (
    jsonb_typeof(unlock) = 'object'
    and (
      unlock->>'type' = 'none'
      or (
        unlock->>'type' = 'levelsCompleted'
        and jsonb_typeof(unlock->'value') = 'number'
        and (unlock->>'value') ~ '^[1-9][0-9]*$'
      )
    )
  ),
  constraint content_packs_title_object_check check (
    jsonb_typeof(title) = 'object'
  )
);

create table public.pack_versions (
  pack_id text not null references public.content_packs (id) on delete cascade,
  version int not null,
  created_at timestamptz not null default now(),
  is_current boolean not null default false,
  constraint pack_versions_pkey primary key (pack_id, version),
  constraint pack_versions_version_check check (version >= 1)
);

create unique index pack_versions_one_current_idx
  on public.pack_versions (pack_id)
  where is_current;

create table public.pack_assets (
  pack_id text not null,
  version int not null,
  asset_id text not null,
  storage_path text not null,
  sha256 text not null,
  size_bytes int not null,
  accessibility_label jsonb not null,
  constraint pack_assets_pkey primary key (pack_id, version, asset_id),
  constraint pack_assets_version_fkey foreign key (pack_id, version)
    references public.pack_versions (pack_id, version) on delete cascade,
  constraint pack_assets_asset_id_check check (length(asset_id) >= 1),
  constraint pack_assets_storage_path_check check (length(storage_path) >= 1),
  constraint pack_assets_sha256_check check (sha256 ~ '^[0-9a-f]{64}$'),
  constraint pack_assets_size_bytes_check check (size_bytes >= 0),
  constraint pack_assets_accessibility_label_check check (
    jsonb_typeof(accessibility_label) = 'object'
  )
);

alter table public.content_packs enable row level security;
alter table public.pack_versions enable row level security;
alter table public.pack_assets enable row level security;

revoke all on table public.content_packs from anon, authenticated;
revoke all on table public.pack_versions from anon, authenticated;
revoke all on table public.pack_assets from anon, authenticated;

grant select, insert, update, delete on table public.content_packs to service_role;
grant select, insert, update, delete on table public.pack_versions to service_role;
grant select, insert, update, delete on table public.pack_assets to service_role;
