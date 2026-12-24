# admin-api Edge Function

Deploy this function from the Supabase CLI after linking your project:

```sh
supabase functions deploy admin-api
supabase secrets set RESEND_API_KEY=re_xxx CLUB_FROM_EMAIL="Kigali Eagles <noreply@your-domain>"
```

Supabase provides `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to deployed Edge Functions. Never put the service-role key in the website.

The function checks the caller's access token and requires an active `super_admin` profile before it can:
- invite a staff member by email with a non-super-admin role;
- approve or reject a pending registration;
- write dashboard notifications and audit events;
- send the registration decision email when Resend is configured.

The invited user must accept the Supabase invitation and sign in. The first Super Admin is bootstrapped manually as described in `supabase/SETUP.md`.

Email sending is optional until a verified sending domain and Resend API key are configured. A failed email provider request does not undo the database decision; configure provider monitoring before production use.
