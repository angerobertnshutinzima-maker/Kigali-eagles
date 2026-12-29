-- Kigali Eagles website content editor
-- Run in Supabase SQL Editor after the existing schema is installed.
create table if not exists public.site_content (
  slug text primary key check (slug in ('home','about','vision','mission')),
  title text not null check (char_length(title) between 1 and 160),
  body text not null check (char_length(body) between 1 and 3000),
  is_published boolean not null default false,
  updated_by uuid not null references public.profiles(id),
  updated_at timestamptz not null default now()
);
alter table public.site_content drop constraint if exists site_content_slug_check;
alter table public.site_content add constraint site_content_slug_check check (slug in ('home','about','vision','mission','hero','menus','links','site_settings'));
alter table public.site_content drop constraint if exists site_content_body_check;
alter table public.site_content add constraint site_content_body_check check (char_length(body) between 1 and 12000);
alter table public.site_content enable row level security;

-- Allow signed-in users to read their own profile; RLS still limits visible rows.
grant select on public.profiles to authenticated;
grant select on public.site_content to anon, authenticated;
grant insert, update on public.site_content to authenticated;
drop policy if exists "public can read published website content" on public.site_content;
create policy "public can read published website content" on public.site_content
  for select to anon, authenticated using (is_published = true or public.is_super_admin());
drop policy if exists "super admin inserts website content" on public.site_content;
create policy "super admin inserts website content" on public.site_content
  for insert to authenticated with check (public.is_super_admin() and updated_by = (select auth.uid()));
drop policy if exists "super admin updates website content" on public.site_content;
create policy "super admin updates website content" on public.site_content
  for update to authenticated using (public.is_super_admin()) with check (public.is_super_admin() and updated_by = (select auth.uid()));
