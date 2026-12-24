# Kigali Eagles Pickleball Club Website

## Included
- `index.html`: responsive public club website with Home, About, Why Pickleball, Vision/Mission, Gallery, Registration, Contact and Admin preview.
- `supabase/schema.sql`: starter database schema and row-level security policies for a real role-based backend.

## Open the website
1. Unzip this package.
2. Open `index.html` in Chrome to preview it.
3. To publish, upload the folder contents to a static host such as Netlify. The public URL is created by the hosting provider after deployment.

## Important: what works in this package
- Responsive website layout and navigation.
- Registration form validation.
- Demo registrations are stored in the browser's local storage only.
- Demo admin preview can display, approve/reject demo records, and export CSV.
- Demo access code: `EAGLES-DEMO` (not a real password).

## Not live / not production-ready yet
This package does NOT yet include:
- Secure user login or real Super Admin account.
- Shared online database for registrations.
- Real invitations, role assignment, or permissions enforcement.
- Email or live dashboard notifications.
- MTN MoMo collection or payment confirmation.
- Real team photos, confirmed court address, official social URLs, partners, phone number, or official public club email.

Do not use the demo admin code for real security. Do not collect sensitive personal information through the demo form. Do not claim a registration is confirmed based on the local demo.

## Setting up the real role-based admin
1. Create a Supabase project.
2. Open SQL Editor and review/run `supabase/schema.sql`.
3. Set up Supabase Auth and invite the designated Super Admin using the email address confirmed by the club.
4. Add that Auth user's UUID to `public.profiles` with role `super_admin` using the commented bootstrap statement in the SQL file.
5. Implement server-side Edge Functions for:
   - Super Admin-only staff invitations and role changes.
   - Registration notifications to the Super Admin and role-relevant staff.
   - Email delivery through a transactional email provider.
   - MTN MoMo integration using an approved merchant account/provider.
6. Connect the frontend to Supabase using the project's public anon key only. Never put the Supabase `service_role` key or payment secrets in frontend code.
7. Test RLS and permissions with separate test accounts before launch.

### Planned permissions
- Super Admin: full control; receives all notifications; only role permitted to approve/reject registrations.
- Manager: operational/member management access as granted.
- Finance: finance/payment/report access as granted.
- Media Manager: gallery/news/announcement management.
- Viewer: read-only access.

## Content to confirm before public launch
- Exact court/location address (previously discussed area: Nyarutarama, Kigali; confirm before publishing).
- Official contact email and phone/WhatsApp number.
- Official Instagram, X and other social profile URLs.
- Club founding/start date, membership fee and payment instructions.
- Official team photos and partner logos/names.
- MTN MoMo merchant/payment details through a secure provider flow.
