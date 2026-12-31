-- Kigali Eagles: private "Your Thoughts" inbox
create table if not exists public.club_thoughts (
  id uuid primary key default gen_random_uuid(),
  sender_name text,
  sender_contact text,
  message text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  constraint club_thoughts_name_length check (sender_name is null or char_length(sender_name) <= 100),
  constraint club_thoughts_contact_length check (sender_contact is null or char_length(sender_contact) <= 180),
  constraint club_thoughts_message_length check (char_length(message) between 5 and 3000)
);

alter table public.club_thoughts enable row level security;

revoke all on public.club_thoughts from anon, authenticated;
grant insert on public.club_thoughts to anon, authenticated;
grant select, update on public.club_thoughts to authenticated;

drop policy if exists "Anyone can submit a thought" on public.club_thoughts;
create policy "Anyone can submit a thought"
on public.club_thoughts for insert
to anon, authenticated
with check (
  char_length(message) between 5 and 3000
  and (sender_name is null or char_length(sender_name) <= 100)
  and (sender_contact is null or char_length(sender_contact) <= 180)
);

drop policy if exists "Only active super admins can read thoughts" on public.club_thoughts;
create policy "Only active super admins can read thoughts"
on public.club_thoughts for select
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'super_admin'
      and p.active = true
  )
);

drop policy if exists "Only active super admins can mark thoughts read" on public.club_thoughts;
create policy "Only active super admins can mark thoughts read"
on public.club_thoughts for update
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'super_admin'
      and p.active = true
  )
)
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'super_admin'
      and p.active = true
  )
);
