-- Kigali Eagles: public attachments for published website content.
-- Run once in Supabase SQL Editor after content-manager-setup.sql.
alter table public.site_content
  add column if not exists attachments jsonb not null default '[]'::jsonb;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('club-attachments','club-attachments',true,52428800,array[
  'image/jpeg','image/png','image/webp',
  'video/mp4','video/webm','video/quicktime',
  'application/pdf','application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'text/plain'
])
on conflict (id) do update
set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "public can view published club attachments" on storage.objects;
create policy "public can view published club attachments"
on storage.objects for select to public
using (bucket_id='club-attachments');

drop policy if exists "super admin uploads club attachments" on storage.objects;
create policy "super admin uploads club attachments"
on storage.objects for insert to authenticated
with check (bucket_id='club-attachments' and public.is_super_admin());

drop policy if exists "super admin deletes club attachments" on storage.objects;
create policy "super admin deletes club attachments"
on storage.objects for delete to authenticated
using (bucket_id='club-attachments' and public.is_super_admin());
