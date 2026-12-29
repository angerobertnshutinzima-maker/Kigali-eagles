-- Kigali Eagles Pickleball Club: Supabase schema
-- Run in Supabase SQL Editor. Review before production use.
-- Public registration is allowed; only Super Admin can approve/reject.

create extension if not exists pgcrypto;

create type public.club_role as enum (
  'super_admin', 'manager', 'finance', 'media_manager', 'viewer'
);

create type public.registration_status as enum (
  'pending', 'approved', 'rejected'
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role public.club_role not null default 'viewer',
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.registrations (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(full_name) between 2 and 120),
  email text not null check (char_length(email) <= 254),
  phone text not null check (char_length(phone) between 5 and 40),
  age_group text,
  experience text,
  message text check (message is null or char_length(message) <= 2000),
  status public.registration_status not null default 'pending',
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  constraint registration_review_consistency check (
    (status = 'pending' and reviewed_by is null and reviewed_at is null)
    or (status <> 'pending' and reviewed_by is not null and reviewed_at is not null)
  )
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid references public.profiles(id) on delete cascade,
  event_type text not null,
  title text not null,
  body text not null,
  related_registration_id uuid references public.registrations(id) on delete cascade,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles(id),
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index registrations_status_created_idx
  on public.registrations(status, created_at desc);
create index notifications_recipient_created_idx
  on public.notifications(recipient_id, created_at desc);
create index audit_logs_created_idx on public.audit_logs(created_at desc);

-- Helper functions use a fixed search_path to avoid search-path attacks.
create or replace function public.current_club_role()
returns public.club_role
language sql
stable
security definer
set search_path = ''
as $$
  select p.role
  from public.profiles p
  where p.id = (select auth.uid()) and p.active = true
  limit 1
$$;

create or replace function public.is_active_club_user()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.active = true
  )
$$;

create or replace function public.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(public.current_club_role() = 'super_admin'::public.club_role, false)
$$;

-- Prevent users from changing their own role or active flag.
create or replace function public.protect_profile_privileges()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is not null
     and old.id = auth.uid()
     and not public.is_super_admin()
     and (new.role is distinct from old.role or new.active is distinct from old.active) then
    raise exception 'Only a Super Admin can change roles or account status';
  end if;
  new.updated_at = now();
  return new;
end;
$$;

create trigger protect_profile_privileges_trigger
before update on public.profiles
for each row execute function public.protect_profile_privileges();

-- Registration decisions can only be made by a Super Admin.
create or replace function public.guard_registration_review()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status is distinct from old.status
     or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at
     or new.review_note is distinct from old.review_note then
    if not public.is_super_admin() and coalesce(auth.role(), '') <> 'service_role' then
      raise exception 'Only the Super Admin may approve or reject registrations';
    end if;
    if new.status = 'pending'::public.registration_status then
      new.reviewed_by = null;
      new.reviewed_at = null;
    else
      new.reviewed_by = coalesce(auth.uid(), new.reviewed_by);
      new.reviewed_at = now();
    end if;
  end if;
  return new;
end;
$$;

create trigger guard_registration_review_trigger
before update on public.registrations
for each row execute function public.guard_registration_review();

alter table public.profiles enable row level security;
grant select on public.profiles to authenticated;
alter table public.registrations enable row level security;
alter table public.notifications enable row level security;
alter table public.audit_logs enable row level security;

-- Profiles: users can read their own profile; Super Admin manages all profiles.
create policy "profile read self or super admin"
on public.profiles for select to authenticated
using (id = (select auth.uid()) or public.is_super_admin());

create policy "super admin manages profiles"
on public.profiles for all to authenticated
using (public.is_super_admin())
with check (public.is_super_admin());

-- Public visitors may submit a pending registration only.
grant insert on public.registrations to anon, authenticated;
grant select, update on public.registrations to authenticated;

create policy "public submit pending registration"
on public.registrations for insert to anon, authenticated
with check (
  status = 'pending'::public.registration_status
  and reviewed_by is null
  and reviewed_at is null
  and review_note is null
);

-- Club staff may view registrations according to role. Finance is limited to
-- registration/payment-related operational review; approval remains Super Admin only.
create policy "authorized staff read registrations"
on public.registrations for select to authenticated
using (
  public.current_club_role() in (
    'super_admin'::public.club_role,
    'manager'::public.club_role,
    'finance'::public.club_role,
    'media_manager'::public.club_role,
    'viewer'::public.club_role
  )
);

create policy "super admin updates registrations"
on public.registrations for update to authenticated
using (public.is_super_admin())
with check (public.is_super_admin());

-- Notifications are visible only to their recipient and Super Admin.
create policy "recipient or super admin reads notifications"
on public.notifications for select to authenticated
using (recipient_id = (select auth.uid()) or public.is_super_admin());

create policy "recipient marks own notification read"
on public.notifications for update to authenticated
using (recipient_id = (select auth.uid()))
with check (recipient_id = (select auth.uid()));

-- Audit history is read-only to Super Admin; writes should be server-side only.
create policy "super admin reads audit logs"
on public.audit_logs for select to authenticated
using (public.is_super_admin());

revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;
revoke all on public.audit_logs from anon, authenticated;
grant select on public.audit_logs to authenticated;

-- Bootstrap the first Super Admin manually AFTER creating that user in
-- Supabase Authentication > Users. Replace the UUID below with that user's ID.
-- Run this statement as the project owner in SQL Editor:
--
-- insert into public.profiles (id, full_name, role)
-- values ('AUTH-USER-UUID-HERE', 'Club Super Admin', 'super_admin')
-- on conflict (id) do update set role = 'super_admin', active = true;

-- IMPORTANT:
-- 1. Never expose the Supabase service_role key in browser code.
-- 2. Do not allow client-side role changes or staff invitations.
-- 3. Send email notifications and create staff accounts through trusted
--    Edge Functions/server-side code after verifying the caller is Super Admin.
-- 4. Test all policies using separate anon, viewer, manager, finance and
--    Super Admin accounts before collecting real member data.

-- Team photo gallery: uploads remain drafts until published by Super Admin.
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
create index if not exists club_photos_published_created_idx on public.club_photos(is_published, created_at desc);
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
values ('club-gallery', 'club-gallery', true, 8388608, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=excluded.public, file_size_limit=excluded.file_size_limit, allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "public can view club gallery images" on storage.objects;
create policy "public can view club gallery images" on storage.objects for select to public using (bucket_id = 'club-gallery');
drop policy if exists "super admin uploads club gallery images" on storage.objects;
create policy "super admin uploads club gallery images" on storage.objects for insert to authenticated
  with check (bucket_id = 'club-gallery' and public.is_super_admin());
drop policy if exists "super admin deletes club gallery images" on storage.objects;
create policy "super admin deletes club gallery images" on storage.objects for delete to authenticated
  using (bucket_id = 'club-gallery' and public.is_super_admin());
