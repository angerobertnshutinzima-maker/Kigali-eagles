-- Run this migration in Supabase SQL Editor AFTER the existing club schema.
-- Safe to run again. Only active Super Admins can upload, publish, unpublish or delete photos.

create table if not exists public.club_photos (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  caption text check (caption is null or char_length(caption) <= 240),
  storage_path text not null unique,
  uploaded_by uuid not null references public.profiles(id),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists club_photos_published_created_idx
  on public.club_photos(is_published, created_at desc);
alter table public.club_photos enable row level security;
grant select on public.club_photos to anon, authenticated;
grant insert, update, delete on public.club_photos to authenticated;

drop policy if exists "public can read published club photos" on public.club_photos;
create policy "public can read published club photos" on public.club_photos for select to anon, authenticated
  using (is_published = true or public.is_super_admin());
drop policy if exists "super admin inserts club photos" on public.club_photos;
create policy "super admin inserts club photos" on public.club_photos for insert to authenticated
  with check (public.is_super_admin() and uploaded_by = (select auth.uid()) and is_published = false);
drop policy if exists "super admin updates club photos" on public.club_photos;
create policy "super admin updates club photos" on public.club_photos for update to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());
drop policy if exists "super admin deletes club photos" on public.club_photos;
create policy "super admin deletes club photos" on public.club_photos for delete to authenticated
  using (public.is_super_admin());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('club-gallery', 'club-gallery', true, 52428800, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=excluded.public, file_size_limit=excluded.file_size_limit, allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "public can view club gallery images" on storage.objects;
create policy "public can view club gallery images" on storage.objects for select to public using (bucket_id = 'club-gallery');
drop policy if exists "super admin uploads club gallery images" on storage.objects;
create policy "super admin uploads club gallery images" on storage.objects for insert to authenticated
  with check (bucket_id = 'club-gallery' and public.is_super_admin());
drop policy if exists "super admin deletes club gallery images" on storage.objects;
create policy "super admin deletes club gallery images" on storage.objects for delete to authenticated
  using (bucket_id = 'club-gallery' and public.is_super_admin());
