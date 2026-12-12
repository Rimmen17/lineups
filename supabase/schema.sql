-- Lineup Book: VALORANT utility lineups (rimmen17.github.io/lineups).
-- Lives in the shared Krarim project (rdabjsryzearizqbafpu) beside Krarim, Kririm, The Rimmens, Rimbak, Automater and AMR.
-- Adds only lineup_* tables, one function and one public storage bucket; touches nothing the other sites use.
-- Access: everyone (no login) reads lineups and media; only accounts in lineup_admins (Christian's Rimbak login) write.

begin;

do $$ begin
  if not exists (select 1 from auth.users where email = 'christian@familiekalender.example') then
    raise exception 'Christian''s login christian@familiekalender.example not found; nothing created';
  end if;
end $$;

create table public.lineup_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create or replace function public.lineup_is_admin() returns boolean
  language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.lineup_admins where user_id = auth.uid()) $$;
revoke all on function public.lineup_is_admin() from public, anon;
grant execute on function public.lineup_is_admin() to authenticated;

create table public.lineup_entries (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 120),
  agent text not null check (length(btrim(agent)) between 1 and 40),
  ability text not null check (length(btrim(ability)) between 1 and 40),
  map text not null check (length(btrim(map)) between 1 and 40),
  site text not null check (site in ('A', 'B', 'C', 'Mid', 'Other')),
  side text not null check (side in ('Attack', 'Defense')),
  throw_type text not null default '' check (length(throw_type) <= 80),
  stand text not null default '' check (length(stand) <= 300),
  aim text not null default '' check (length(aim) <= 300),
  land text not null default '' check (length(land) <= 300),
  video text not null default '' check (length(video) <= 500 and (video = '' or video ~ '^https://')),
  notes text not null default '' check (length(notes) <= 2000),
  tested boolean not null default false,
  shots jsonb not null default '{}'::jsonb check (jsonb_typeof(shots) = 'object'),
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index lineup_entries_created_idx on public.lineup_entries(created_at desc);

alter table public.lineup_admins enable row level security;
alter table public.lineup_entries enable row level security;

revoke all on public.lineup_admins, public.lineup_entries from anon, authenticated;
grant select on public.lineup_admins to authenticated;
grant select on public.lineup_entries to anon, authenticated;
grant insert, update, delete on public.lineup_entries to authenticated;

create policy "lineup: see own admin row" on public.lineup_admins
  for select to authenticated using (user_id = auth.uid());
create policy "lineup: everyone reads" on public.lineup_entries
  for select to anon, authenticated using (true);
create policy "lineup: admins add" on public.lineup_entries
  for insert to authenticated with check (public.lineup_is_admin());
create policy "lineup: admins change" on public.lineup_entries
  for update to authenticated using (public.lineup_is_admin()) with check (public.lineup_is_admin());
create policy "lineup: admins delete" on public.lineup_entries
  for delete to authenticated using (public.lineup_is_admin());

-- public bucket for screenshots, GIFs and clips (max 20 MB a file); files are read through public URLs,
-- only admins may list, add, change or delete them
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lineups', 'lineups', true, 20971520,
        array['image/png', 'image/jpeg', 'image/webp', 'image/gif', 'video/mp4', 'video/webm']);

create policy "lineup: admins list media" on storage.objects
  for select to authenticated using (bucket_id = 'lineups' and public.lineup_is_admin());
create policy "lineup: admins add media" on storage.objects
  for insert to authenticated with check (bucket_id = 'lineups' and public.lineup_is_admin());
create policy "lineup: admins change media" on storage.objects
  for update to authenticated using (bucket_id = 'lineups' and public.lineup_is_admin())
  with check (bucket_id = 'lineups' and public.lineup_is_admin());
create policy "lineup: admins delete media" on storage.objects
  for delete to authenticated using (bucket_id = 'lineups' and public.lineup_is_admin());

-- Christian (his Rimbak login) is the only admin
insert into public.lineup_admins (user_id)
select id from auth.users where email = 'christian@familiekalender.example';

commit;
