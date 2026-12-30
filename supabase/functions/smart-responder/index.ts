// Supabase Edge Function: smart-responder
// Deploy with: supabase functions deploy smart-responder
// Supabase provides SUPABASE_URL and SUPABASE_SECRET_KEYS; custom secrets: RESEND_API_KEY, CLUB_FROM_EMAIL
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  let publishableKey: string | undefined;
  let secretKey: string | undefined;
  try {
    const publishableKeys = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") || "{}");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}");
    publishableKey = publishableKeys.default;
    secretKey = secretKeys.default;
  } catch {
    return json({ error: "Supabase API keys configuration is invalid" }, 500);
  }
  if (!url || !publishableKey || !secretKey) {
    return json({ error: "Server is not configured: default Supabase API keys are unavailable" }, 500);
  }

  const authHeader = req.headers.get("Authorization") || "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Sign-in required" }, 401);
  const token = authHeader.slice(7);

  // Verify the signed-in user with the publishable key and their JWT.
  const authClient = createClient(url, publishableKey, {
    auth: { persistSession: false },
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userError } = await authClient.auth.getUser();
  if (userError || !userData.user) return json({ error: "Invalid session" }, 401);

  // Use the secret key only as an apikey header; new sb_secret keys are not JWTs.
  const admin = createClient(url, secretKey, {
    auth: { persistSession: false },
    global: {
      fetch: (input, init = {}) => {
        const headers = new Headers(init.headers);
        headers.delete("Authorization");
        headers.set("apikey", secretKey);
        return fetch(input, { ...init, headers });
      },
    },
  });

  const { data: actor, error: profileError } = await admin
    .from("profiles").select("id,role,active,full_name").eq("id", userData.user.id).maybeSingle();
  if (profileError || !actor || !actor.active || actor.role !== "super_admin") {
    return json({
      error: "Only an active Super Admin can perform this action",
      diagnostic: {
        auth_user_id: userData.user.id,
        auth_email: userData.user.email,
        profile_found: !!actor,
        profile_error: profileError?.message ?? null,
        profile_role: actor?.role ?? null,
        profile_active: actor?.active ?? null
      }
    }, 403);
  }

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "Invalid JSON" }, 400); }

  if (body.action === "invite_staff") {
    const email = String(body.email || "").trim().toLowerCase();
    const fullName = String(body.full_name || "").trim();
    const role = String(body.role || "");
    const allowed = ["manager", "finance", "media_manager", "viewer"];
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || fullName.length < 2 || fullName.length > 120 || !allowed.includes(role)) {
      return json({ error: "Provide a valid email, full name and staff role" }, 400);
    }
    const { data: invited, error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
      data: { full_name: fullName },
    });
    if (inviteError || !invited.user) return json({ error: inviteError?.message || "Invitation failed" }, 400);
    const { error: insertError } = await admin.from("profiles").upsert({
      id: invited.user.id, full_name: fullName, role, active: true,
    });
    if (insertError) return json({ error: "User invited but profile creation failed: " + insertError.message }, 500);
    await admin.from("audit_logs").insert({
      actor_id: actor.id, action: "invite_staff", entity_type: "profile",
      entity_id: invited.user.id, details: { email, role },
    });
    return json({ ok: true, invited_user_id: invited.user.id });
  }

  if (body.action === "review_registration") {
    const id = String(body.registration_id || "");
    const status = String(body.status || "");
    const note = body.review_note == null ? null : String(body.review_note).slice(0, 2000);
    if (!/^[0-9a-f-]{36}$/i.test(id) || !["approved", "rejected"].includes(status)) {
      return json({ error: "Invalid registration decision" }, 400);
    }
    const { data: registration, error: reviewError } = await admin
      .from("registrations")
      .update({ status, review_note: note, reviewed_by: actor.id, reviewed_at: new Date().toISOString() })
      .eq("id", id).eq("status", "pending")
      .select("id,full_name,email,status").maybeSingle();
    if (reviewError) return json({ error: reviewError.message }, 400);
    if (!registration) return json({ error: "Registration not found or already reviewed" }, 404);

    const { data: admins } = await admin.from("profiles").select("id").eq("role", "super_admin").eq("active", true);
    const notificationRows = (admins || []).map((p) => ({
      recipient_id: p.id, event_type: "registration_reviewed",
      title: "Registration " + status,
      body: registration.full_name + "'s registration was " + status + ".",
      related_registration_id: registration.id,
    }));
    if (notificationRows.length) await admin.from("notifications").insert(notificationRows);

    let email_sent = false;
    let email_error: string | null = null;
    const resendKey = Deno.env.get("RESEND_API_KEY");
    const from = Deno.env.get("CLUB_FROM_EMAIL");
    if (!resendKey || !from) {
      email_error = "Email service is not configured. Set RESEND_API_KEY and CLUB_FROM_EMAIL in Supabase Edge Function secrets.";
    } else {
      const decision = status === "approved" ? "approved" : "rejected";
      try {
        const emailResponse = await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: { "Authorization": "Bearer " + resendKey, "Content-Type": "application/json" },
          body: JSON.stringify({
            from, to: [registration.email],
            subject: "Kigali Eagles registration update",
            html: "<p>Hello " + escapeHtml(registration.full_name) + ",</p><p>Your Kigali Eagles Pickleball Club registration has been " + decision + ".</p><p>— Kigali Eagles</p>",
          }),
        });
        if (emailResponse.ok) {
          email_sent = true;
        } else {
          const providerMessage = await emailResponse.text();
          email_error = "Email provider returned HTTP " + emailResponse.status + (providerMessage ? ": " + providerMessage.slice(0, 300) : "");
        }
      } catch (emailException) {
        email_error = emailException instanceof Error ? emailException.message : String(emailException);
      }
    }
    await admin.from("audit_logs").insert({
      actor_id: actor.id, action: status, entity_type: "registration",
      entity_id: registration.id, details: { review_note: note },
    });
    return json({ ok: true, registration, email_sent, email_error });
  }

  return json({ error: "Unknown action" }, 400);
});

function escapeHtml(value: string) {
  return value.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
}
