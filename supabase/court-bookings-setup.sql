-- Kigali Eagles court booking setup
-- Run this once in Supabase SQL Editor before accepting live bookings.
create extension if not exists btree_gist;

create table if not exists public.court_bookings (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(full_name) between 2 and 120),
  email text not null check (char_length(email) between 5 and 254),
  phone text not null check (char_length(phone) between 5 and 40),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  duration_hours integer not null check (duration_hours between 1 and 4),
  amount_rwf integer not null check (amount_rwf = duration_hours * 5000),
  payment_method text not null default 'MTN_MOMO' check (payment_method = 'MTN_MOMO'),
  payment_reference text not null check (char_length(payment_reference) between 4 and 80),
  status text not null default 'pending' check (status in ('pending','confirmed','rejected','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint court_booking_time_valid check (ends_at > starts_at),
  constraint court_booking_duration_valid check (ends_at = starts_at + make_interval(hours => duration_hours))
);

-- Prevent two pending/confirmed bookings from overlapping.
alter table public.court_bookings
  drop constraint if exists court_bookings_no_overlap;
alter table public.court_bookings
  add constraint court_bookings_no_overlap
  exclude using gist (tstzrange(starts_at, ends_at, '[)') with &&)
  where (status in ('pending','confirmed'));

create index if not exists court_bookings_starts_at_idx
  on public.court_bookings(starts_at);
create index if not exists court_bookings_status_created_idx
  on public.court_bookings(status, created_at desc);

alter table public.court_bookings enable row level security;
grant insert on public.court_bookings to anon, authenticated;
grant select, update on public.court_bookings to authenticated;

drop policy if exists "public can request court bookings" on public.court_bookings;
create policy "public can request court bookings"
  on public.court_bookings for insert to anon, authenticated
  with check (
    status = 'pending'
    and payment_method = 'MTN_MOMO'
    and amount_rwf = duration_hours * 5000
  );

drop policy if exists "super admin reads court bookings" on public.court_bookings;
create policy "super admin reads court bookings"
  on public.court_bookings for select to authenticated
  using (public.is_super_admin());

drop policy if exists "super admin updates court bookings" on public.court_bookings;
create policy "super admin updates court bookings"
  on public.court_bookings for update to authenticated
  using (public.is_super_admin())
  with check (public.is_super_admin());

-- The club must verify each MoMo transaction manually before confirming a booking.

-- Return only whether a requested time range is available; no customer data is exposed.
create or replace function public.is_court_booking_available(
  p_starts_at timestamptz,
  p_ends_at timestamptz
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_ends_at > p_starts_at
    and not exists (
      select 1
      from public.court_bookings b
      where b.status in ('pending','confirmed')
        and tstzrange(b.starts_at, b.ends_at, '[)') && tstzrange(p_starts_at, p_ends_at, '[)')
    );
$$;
grant execute on function public.is_court_booking_available(timestamptz, timestamptz) to anon, authenticated;
