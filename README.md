# Kigali Eagles Pickleball Club Website

Responsive public website and a Supabase-backed admin portal for Kigali Eagles.

## Main pages
- `index.html` — public club website and membership registration form.
- `admin.html` — staff sign-in, registration review, dashboard notifications and Super Admin staff invitations.

## Backend
- `supabase/schema.sql` — database schema, roles, row-level security and audit tables.
- `supabase/functions/admin-api` — protected staff invitation and registration review actions.
- `supabase/functions/registration-webhook` — notifies active Super Admins when a new registration is received.
- `supabase/SETUP.md` and `supabase/DEPLOYMENT.md` — setup instructions.

## Quick start
1. Create a Supabase project.
2. Add the Project URL and anon/public key to `supabase-config.js`.
3. Run `supabase/schema.sql` in the Supabase SQL Editor.
4. Create the first Auth user for the club owner and add its Super Admin profile using the SQL in `supabase/SETUP.md`.
5. Deploy both Edge Functions and configure secrets and the database webhook using `supabase/DEPLOYMENT.md`.
6. Publish the repository with HTTPS hosting and open `/admin.html`.

The website is not production-ready until the external Supabase and email-provider setup is completed and tested. Never commit a service-role key, email-provider API key, password or webhook secret.
