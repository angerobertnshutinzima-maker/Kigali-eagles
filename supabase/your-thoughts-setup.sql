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


-- Optional private attachments for Your Thoughts submissions
alter table public.club_thoughts
  add column if not exists attachment_path text,
  add column if not exists attachment_name text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'club-thought-attachments',
  'club-thought-attachments',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp','image/gif','application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']
)
on conflict (id) do update set
  public = false,
  file_size_limit = 10485760,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Visitors can upload thought attachments" on storage.objects;
create policy "Visitors can upload thought attachments"
on storage.objects for insert
to anon, authenticated
with check (bucket_id = 'club-thought-attachments');

drop policy if exists "Only active super admins can read thought attachments" on storage.objects;
create policy "Only active super admins can read thought attachments"
on storage.objects for select
to authenticated
using (
  bucket_id = 'club-thought-attachments'
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'super_admin'
      and p.active = true
  )
);
