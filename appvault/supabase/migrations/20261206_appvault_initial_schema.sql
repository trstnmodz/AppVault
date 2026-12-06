-- Already applied to project bjyjyohidgvukimxkwee (PassVault) as "appvault_initial_schema".
-- AppVault v1: opt-in, client-side-encrypted sync. The server only ever stores ciphertext.

create table public.vault_profiles (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  kdf_salt text not null,
  kdf_params jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.sync_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('app_entry','credential','vault_file')),
  record_id uuid not null,
  ciphertext text not null check (length(ciphertext) <= 1000000),
  version integer not null default 1,
  is_deleted boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (user_id, kind, record_id)
);
create index sync_records_user_updated_idx on public.sync_records (user_id, updated_at);

alter table public.vault_profiles enable row level security;
alter table public.sync_records enable row level security;

create policy "vault_profiles_select_own" on public.vault_profiles for select to authenticated using ((select auth.uid()) = user_id);
create policy "vault_profiles_insert_own" on public.vault_profiles for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "vault_profiles_update_own" on public.vault_profiles for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "vault_profiles_delete_own" on public.vault_profiles for delete to authenticated using ((select auth.uid()) = user_id);

create policy "sync_records_select_own" on public.sync_records for select to authenticated using ((select auth.uid()) = user_id);
create policy "sync_records_insert_own" on public.sync_records for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "sync_records_update_own" on public.sync_records for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "sync_records_delete_own" on public.sync_records for delete to authenticated using ((select auth.uid()) = user_id);

insert into storage.buckets (id, name, public, file_size_limit)
values ('vault-backups', 'vault-backups', false, 52428800) on conflict (id) do nothing;

create policy "vault_backups_select_own" on storage.objects for select to authenticated
  using (bucket_id = 'vault-backups' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "vault_backups_insert_own" on storage.objects for insert to authenticated
  with check (bucket_id = 'vault-backups' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "vault_backups_update_own" on storage.objects for update to authenticated
  using (bucket_id = 'vault-backups' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "vault_backups_delete_own" on storage.objects for delete to authenticated
  using (bucket_id = 'vault-backups' and (storage.foldername(name))[1] = (select auth.uid())::text);
