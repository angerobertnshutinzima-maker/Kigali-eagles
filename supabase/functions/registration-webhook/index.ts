// Supabase Database Webhook target for INSERT/UPDATE events on public.registrations and public.court_bookings.
// Configure webhooks to POST standard Supabase payloads with x-webhook-secret.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok");
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const expected = Deno.env.get("REGISTRATION_WEBHOOK_SECRET");
  if (!expected || req.headers.get("x-webhook-secret") !== expected) return new Response("Unauthorized", { status: 401 });
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return new Response("Server configuration missing", { status: 500 });
  const supabase = createClient(url, key, { auth: { persistSession: false } });
  let payload: any;
  try { payload = await req.json(); } catch { return new Response("Invalid JSON", { status: 400 }); }
  const table = payload.table;
  const event = payload.type;
  const record = payload.record || {};
  const previous = payload.old_record || {};
  if (payload.schema !== "public" || !["registrations", "court_bookings"].includes(table) || !["INSERT", "UPDATE"].includes(event) || !record.id) {
    return new Response("Ignored", { status: 200 });
  }
  // Ignore UPDATE events unless the booking status actually changed.
  if (table === "court_bookings" && event === "UPDATE" && record.status === previous.status) return new Response("Ignored", { status: 200 });

  const { data: admins, error: adminError } = await supabase.from("profiles")
    .select("id,full_name").eq("role", "super_admin").eq("active", true);
  if (adminError) return new Response("Could not load admins", { status: 500 });
  if (!admins?.length) return new Response("No active Super Admin", { status: 200 });

  let eventType = "", title = "", body = "";
  if (table === "registrations") {
    eventType = event === "INSERT" ? "new_registration" : "registration_updated";
    title = event === "INSERT" ? "New membership registration" : "Membership application updated";
    body = String(record.full_name || "A member") + (event === "INSERT" ? " submitted a membership application." : " has a membership application update: " + String(record.status || "updated") + ".");
  } else {
    eventType = event === "INSERT" ? "new_booking" : "booking_status_updated";
    title = event === "INSERT" ? "New court booking request" : "Court booking status updated";
    const start = record.starts_at ? new Date(record.starts_at).toLocaleString("en-GB", { timeZone: "Africa/Kigali" }) : "time not specified";
    const end = record.ends_at ? new Date(record.ends_at).toLocaleTimeString("en-GB", { timeZone: "Africa/Kigali", hour: "2-digit", minute: "2-digit" }) : "";
    body = String(record.full_name || "A customer") + (event === "INSERT" ? " requested a court booking for " : " booking is now " + String(record.status || "updated") + " for ") + start + (end ? "–" + end : "") + ".";
  }

  const { error: insertError } = await supabase.from("notifications").insert(admins.map((admin) => ({
    recipient_id: admin.id, event_type: eventType, title, body,
    related_registration_id: table === "registrations" ? record.id : null
  })));
  if (insertError) return new Response("Could not create dashboard notifications", { status: 500 });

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
          from, to: [email], subject: "Kigali Eagles alert: " + title,
          html: "<p>" + escapeHtml(body) + "</p><p>Sign in to the Kigali Eagles Admin Portal for details.</p>"
        })
      });
    }
  }
  return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
});
function escapeHtml(value: string) {
  return value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
}