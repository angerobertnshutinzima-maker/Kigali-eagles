# Kigali Eagles Admin Portal — setup guide

## What is included
- `admin.html`: Supabase email/password login, role/profile check, registration dashboard, Super Admin-only approve/reject controls, staff invitation form, and dashboard notifications.
- `supabase-config.js`: browser-safe configuration placeholders.
- `schema.sql`: database tables, roles, row-level security, and the `club-gallery` Storage bucket for team photos.

## 1. Create a Supabase project
Create a project at https://supabase.com/dashboard. Open **Project Settings → API** and copy:
- Project URL
- anon / publishable public key

Put those two values in the root `supabase-config.js` file. This file is public by design. Never paste a `service_role` or secret key here or into GitHub.

## 2. Create the database
In Supabase, open **SQL Editor → New query**, paste the full contents of `supabase/schema.sql`, and run it.

## 3. Create the first Super Admin
In Supabase **Authentication → Users**, add the club owner's email:
`Kigali.eagles.pickleball.club@gmail.com`

Use the invite flow so the owner can set their own password. After the user exists, copy that user's UUID. In SQL Editor run the statement below, replacing the UUID and name:

```sql
insert into public.profiles (id, full_name, role, active)
values ('PASTE_AUTH_USER_UUID', 'Kigali Eagles Super Admin', 'super_admin', true)
on conflict (id) do update
set full_name = excluded.full_name, role = 'super_admin', active = true;
```

Do not share the password with anyone. Do not create staff accounts by inserting directly into `auth.users`.

## 4. Team photo gallery\nThe updated schema creates the public-read `club-gallery` Storage bucket and a `club_photos` table. Only an active Super Admin can upload, publish, unpublish or delete photos. Uploads remain Draft until published. Because the existing club schema is already installed, run only `supabase/gallery-setup.sql` in Supabase SQL Editor (do not rerun the full schema file). Photos must be JPG, PNG or WebP and no larger than 8 MB.\n\n## 5. Website content editor
The `supabase/content-manager-setup.sql` migration creates the secure `site_content` table. Run this SQL in Supabase SQL Editor. In Admin Dashboard, the Super Admin can edit Home, About Us, Our Vision and Our Mission, save Drafts, and Publish. Only published content appears publicly; the public website inserts text as plain text, not HTML.\n\n## 6. Open the admin portal
Publish the repository using GitHub Pages (Settings → Pages → Deploy from branch → main → /(root)), or use your configured hosting provider. Open `/admin.html`, sign in with the invited Super Admin email and password.

## 7. Important current limits
- The admin portal and public registration form are wired for Supabase, but neither will work until a real Supabase project is configured, the SQL is run, and `supabase-config.js` is filled in.
- Staff invitations and approval actions use the protected `smart-responder` Edge Function; deploy it before using those dashboard actions.
- New-registration email and dashboard notifications use the `registration-webhook` Edge Function and a Supabase Database Webhook; follow `DEPLOYMENT.md`.
- Manager, Finance, Media Manager and Viewer access is enforced by database role policies where policies exist. Registration approval is restricted to Super Admin.
- Test with separate accounts before collecting real member data.

## Security
Never expose service-role keys in HTML, JavaScript, GitHub, screenshots or chat. Keep staff invitations and email provider secrets in Supabase Edge Function secrets. Use strong unique passwords and enable email confirmation / MFA where available.
