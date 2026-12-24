// Database Webhook target for INSERT events on public.registrations.
// Configure Supabase Database Webhook to POST to this function with
// header x-webhook-secret matching REGISTRATION_WEBHOOK_SECRET.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok");
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const expected = Deno.env.get("REGISTRATION_WEBHOOK_SECRET");
  if (!expected || req.headers.get("x-webhook-secret") !== expected) {
    return new Response("Unauthorized", { status: 401 });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return new Response("Server configuration missing", { status: 500 });
  const supabase = createClient(url, key, { auth: { persistSession: false } });
  let payload: any;
  try { payload = await req.json(); } catch { return new Response("Invalid JSON", { status: 400 }); }
  const registration = payload.record;
  if (payload.type !== "INSERT" || payload.table !== "registrations" || payload.schema !== "public" || !registration?.id) {
    return new Response("Ignored", { status: 200 });
  }

  const { data: admins } = await supabase.from("profiles")
    .select("id,full_name").eq("role", "super_admin").eq("active", true);
  if (!admins?.length) return new Response("No active Super Admin", { status: 200 });

  await supabase.from("notifications").insert(admins.map((admin) => ({
    recipient_id: admin.id,
    event_type: "new_registration",
    title: "New membership registration",
    body: registration.full_name + " submitted a membership application.",
    related_registration_id: registration.id,
  })));

  const resendKey = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("CLUB_FROM_EMAIL");
  if (resendKey && from) {
    for (const admin of admins) {
      const { data: authUser } = await supabase.auth.admin.getUserById(admin.id);
      const email = authUser.user?.email;
      if (!email) continue;
      await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: { Authorization: "Bearer " + resendKey, "Content-Type": "application/json" },
        body: JSON.stringify({
          from, to: [email], subject: "New Kigali Eagles membership registration",
          html: "<p>A new membership application was submitted by <b>" +
            escapeHtml(String(registration.full_name || "A member")) +
            "</b>.</p><p>Sign in to the Kigali Eagles Admin Portal to review it.</p>",
        }),
      });
    }
  }
  return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
});

function escapeHtml(value: string) {
  return value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
}
