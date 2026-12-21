-- Study Buddy: database setup for Supabase
-- Paste this whole file into Supabase → SQL Editor → New query, then click Run.
-- Safe to run more than once.

-- 1. Your study progress: one row per part ("core", "work", "notes:<topic>") per user.
create table if not exists public.study_data (
  user_id    uuid        not null default auth.uid() references auth.users (id) on delete cascade,
  part       text        not null,
  data       jsonb       not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, part)
);

-- 2. Automatic backups: full copies of your progress (daily, and before any first sync or restore).
create table if not exists public.study_backups (
  id         bigint      generated always as identity primary key,
  user_id    uuid        not null default auth.uid() references auth.users (id) on delete cascade,
  reason     text        not null default 'Backup',
  data       jsonb       not null,
  created_at timestamptz not null default now()
);
create index if not exists study_backups_user_created on public.study_backups (user_id, created_at desc);

-- 3. The server stamps the time of every change, so devices can tell which copy is newer.
create or replace function public.study_touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists study_data_touch on public.study_data;
create trigger study_data_touch before insert or update on public.study_data
  for each row execute function public.study_touch_updated_at();

-- 4. Security: Row Level Security, so each signed-in person can only see and change their own rows.
alter table public.study_data    enable row level security;
alter table public.study_backups enable row level security;

drop policy if exists "own data"    on public.study_data;
drop policy if exists "own backups" on public.study_backups;
create policy "own data" on public.study_data
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "own backups" on public.study_backups
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Signed-out visitors get no access at all; signed-in users get access only through the rules above.
revoke all on public.study_data, public.study_backups from anon;
grant select, insert, update, delete on public.study_data, public.study_backups to authenticated;
