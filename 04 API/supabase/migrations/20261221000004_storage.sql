-- Private Storage bucket for content pack assets and thumbnails.
-- Only signed URLs minted by Edge Functions (service_role) leave the API; no anon/authenticated policies.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'content-packs',
  'content-packs',
  false,
  5242880,
  array['image/png']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;
