-- Kigali Eagles: secure member-free and customer-paid court bookings.
-- Run AFTER court-bookings-setup.sql in the Supabase SQL Editor.

alter table public.court_bookings
  add column if not exists booking_type text not null default 'customer',
  add column if not exists registration_id uuid references public.registrations(id);

alter table public.court_bookings
  drop constraint if exists court_bookings_amount_rwf_check;
alter table public.court_bookings
  drop constraint if exists court_bookings_payment_reference_check;
alter table public.court_bookings
  drop constraint if exists court_bookings_booking_type_check;
alter table public.court_bookings
  drop constraint if exists court_bookings_payment_rules_check;

alter table public.court_bookings
  alter column payment_reference drop not null,
  alter column amount_rwf drop default;

alter table public.court_bookings
  add constraint court_bookings_booking_type_check
    check (booking_type in ('customer','member')),
  add constraint court_bookings_payment_rules_check
    check (
      (booking_type = 'member' and amount_rwf = 0 and payment_reference is null and registration_id is not null)
      or
      (booking_type = 'customer' and amount_rwf = duration_hours * 5000
       and payment_reference is not null and char_length(payment_reference) between 4 and 80
       and registration_id is null)
    );

create index if not exists court_bookings_registration_idx
  on public.court_bookings(registration_id);

-- Public clients may no longer insert bookings directly. All requests must pass
-- through this server-side function, which calculates the price and verifies membership.
drop policy if exists "public can request court bookings" on public.court_bookings;
revoke insert on public.court_bookings from anon, authenticated;

create or replace function public.create_court_booking(
  p_full_name text,
  p_email text,
  p_phone text,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_duration_hours integer,
  p_booking_type text,
  p_payment_reference text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_registration_id uuid;
  v_booking_id uuid;
  v_amount integer;
  v_reference text;
begin
  if p_full_name is null or char_length(btrim(p_full_name)) not between 2 and 120
     or p_email is null or char_length(btrim(p_email)) not between 5 and 254
     or p_phone is null or char_length(btrim(p_phone)) not between 5 and 40 then
    raise exception 'Please enter a valid name, email and phone number';
  end if;

  if p_duration_hours is null or p_duration_hours not between 1 and 8
     or p_starts_at is null or p_ends_at is null
     or p_starts_at <= now()
     or p_ends_at <> p_starts_at + make_interval(hours => p_duration_hours) then
    raise exception 'Invalid booking date, time or duration';
  end if;

  if p_booking_type not in ('customer','member') then
    raise exception 'Invalid booking type';
  end if;

  if p_booking_type = 'member' then
    select r.id into v_registration_id
    from public.registrations r
    where r.status = 'approved'::public.registration_status
      and lower(btrim(r.email)) = lower(btrim(p_email))
      and regexp_replace(r.phone, '[^0-9]', '', 'g') = regexp_replace(p_phone, '[^0-9]', '', 'g')
      and regexp_replace(lower(btrim(r.full_name)), '[[:space:]]+', ' ', 'g')
          = regexp_replace(lower(btrim(p_full_name)), '[[:space:]]+', ' ', 'g')
    order by r.reviewed_at desc nulls last
    limit 1;

    if v_registration_id is null then
      raise exception 'NOT_REGISTERED: no approved membership matches these details';
    end if;

    v_amount := 0;
    v_reference := null;
  else
    if p_payment_reference is null or char_length(btrim(p_payment_reference)) not between 4 and 80 then
      raise exception 'Customer bookings require a valid MTN MoMo transaction ID';
    end if;
    v_amount := p_duration_hours * 5000;
    v_reference := btrim(p_payment_reference);
    v_registration_id := null;
  end if;

  insert into public.court_bookings (
    full_name, email, phone, starts_at, ends_at, duration_hours,
    amount_rwf, payment_method, payment_reference, booking_type,
    registration_id, status
  ) values (
    btrim(p_full_name), lower(btrim(p_email)), btrim(p_phone),
    p_starts_at, p_ends_at, p_duration_hours,
    v_amount, 'MTN_MOMO', v_reference, p_booking_type,
    v_registration_id, 'pending'
  )
  returning id into v_booking_id;

  return v_booking_id;
end;
$$;

revoke all on function public.create_court_booking(text,text,text,timestamptz,timestamptz,integer,text,text) from public;
grant execute on function public.create_court_booking(text,text,text,timestamptz,timestamptz,integer,text,text) to anon, authenticated;

-- Existing bookings remain customer bookings at the original hourly rate.
