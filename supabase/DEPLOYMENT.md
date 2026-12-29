# Supabase deployment checklist

## CLI setup
Install the Supabase CLI, log in, then link the project:

```sh
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy smart-responder
supabase functions deploy registration-webhook
```

Set function secrets (use your real values locally; do not commit them):

```sh
supabase secrets set RESEND_API_KEY=re_xxxxxxxxx CLUB_FROM_EMAIL="Kigali Eagles <notifications@your-verified-domain>"
supabase secrets set REGISTRATION_WEBHOOK_SECRET="use-a-long-random-secret"
```

Supabase injects `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` into deployed Edge Functions. Do not put the service role key in website JavaScript.

## Database webhook for new registrations
In Supabase Dashboard, open **Database → Webhooks → Create a new webhook**:
- Name: `kigali-eagles-registration-created`
- Table: `public.registrations`
- Events: `INSERT` only
- Type: HTTP Request, POST
- URL: `https://YOUR_PROJECT_REF.supabase.co/functions/v1/registration-webhook`
- Header: `x-webhook-secret: THE_SAME_LONG_RANDOM_SECRET`
- Payload: include the standard record payload (the default Supabase database webhook payload).

The function creates in-dashboard notifications for active Super Admins and emails them using Resend when configured. Verify your sending domain with Resend first.

## Browser configuration
Edit the root `supabase-config.js` with the project URL and anon/public key. Those two values are intended to be public. Never paste a service-role key there.

## First Super Admin
Create the first user through **Authentication → Users → Add user / Invite user**. Copy the Auth user UUID and run the bootstrap SQL in `SETUP.md`. The configured first Super Admin email is `Kigali.eagles.pickleball.club@gmail.com`.

## Staff access
After the first Super Admin can sign in, use **Admin → Roles & access → Invite a staff member**. Choose Manager, Finance, Media Manager or Viewer. Staff receive an invitation email from Supabase Auth.

## Before going live
- Confirm Supabase email templates and SMTP delivery.
- Verify Resend sending domain and sender.
- Test anonymous registration, each staff role, Super Admin review, staff invitation and notifications.
- Enable MFA for administrators where available.
- Add CAPTCHA / rate limiting to the public registration form before promoting it widely.
- Configure hosting with HTTPS and a custom domain if desired.
