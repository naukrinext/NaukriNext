import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "X-Content-Type-Options": "nosniff",
};

function jsonResponse(payload: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function base64UrlEncode(input: Uint8Array): string {
  const bin = Array.from(input, (b) => String.fromCharCode(b)).join("");
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const clean = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\\n/g, "")
    .replace(/\s+/g, "");
  const bin = atob(clean);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFirebaseAccessToken(clientEmail: string, privateKeyPem: string): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(new TextEncoder().encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const claim = base64UrlEncode(
    new TextEncoder().encode(
      JSON.stringify({
        iss: clientEmail,
        scope: "https://www.googleapis.com/auth/firebase.messaging",
        aud: "https://oauth2.googleapis.com/token",
        iat: now,
        exp: now + 3600,
      }),
    ),
  );
  const signingInput = `${header}.${claim}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(privateKeyPem),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(signingInput)),
  );
  const assertion = `${signingInput}.${base64UrlEncode(sig)}`;

  const tokenResp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!tokenResp.ok) {
    throw new Error(`Google OAuth token error: ${tokenResp.status}`);
  }
  const tokenJson = await tokenResp.json();
  return String(tokenJson.access_token);
}

/**
 * Sends Firebase Cloud Messaging (FCM v1) push notifications to registered user devices.
 * Expects either:
 *   1) Webhook invocation with shared secret header `x-webhook-secret` matching `FCM_WEBHOOK_SECRET`
 *   2) Authenticated Admin JWT calling for user notification delivery
 */
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const webhookSecret = Deno.env.get("FCM_WEBHOOK_SECRET");
    const providedWebhookSecret = req.headers.get("x-webhook-secret");
    const authHeader = req.headers.get("Authorization");

    let authorized = Boolean(webhookSecret && providedWebhookSecret === webhookSecret);
    if (!authorized && authHeader) {
      const callerClient = createClient(supabaseUrl, anonKey, {
        global: { headers: { Authorization: authHeader } },
      });
      const { data: userRes } = await callerClient.auth.getUser();
      if (userRes?.user) {
        const { data: roles } = await adminClient
          .from("user_roles")
          .select("role")
          .eq("user_id", userRes.user.id);
        authorized = (roles ?? []).some((r: { role: string }) =>
          ["super_admin", "admin", "support_agent", "moderator"].includes(r.role),
        );
      }
    }

    if (!authorized) {
      return jsonResponse({ error: "Forbidden" }, 403);
    }

    const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
    const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL");
    const privateKey = Deno.env.get("FIREBASE_PRIVATE_KEY");
    if (!projectId || !clientEmail || !privateKey) {
      return jsonResponse(
        { error: "Firebase secrets (FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY) not configured." },
        503,
      );
    }

    const body = await req.json();
    const record = body?.record ?? body ?? {};
    const targetUserId = String(record.user_id ?? "");
    const title = String(record.title ?? "NaukriNext Alert").slice(0, 140);
    const messageBody = String(record.body ?? "").slice(0, 300);
    const requestedRoute = String(record.action_route ?? "").slice(0, 200);
    const route = /^\/(seeker|recruiter)(\/|$)/.test(requestedRoute) && !requestedRoute.includes("\\")
      ? requestedRoute
      : "/seeker";

    if (!targetUserId) {
      return jsonResponse({ error: "user_id is required" }, 400);
    }

    const { data: tokenRows, error: tokenError } = await adminClient
      .from("user_fcm_tokens")
      .select("id, token")
      .eq("user_id", targetUserId);

    if (tokenError) {
      console.error("Could not load FCM tokens", tokenError.message);
      return jsonResponse({ error: "Could not load notification devices" }, 500);
    }

    if (!tokenRows || tokenRows.length === 0) {
      return jsonResponse({ ok: true, sent: 0, reason: "No registered FCM tokens" });
    }

    const accessToken = await getFirebaseAccessToken(clientEmail, privateKey);
    const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;

    let sent = 0;
    let failed = 0;
    const staleIds: number[] = [];

    for (const row of tokenRows as { id: number; token: string }[]) {
      const resp = await fetch(fcmEndpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: row.token,
            notification: { title, body: messageBody },
            data: {
              action_route: route,
              notification_id: String(record.id ?? ""),
              notification_type: String(record.type ?? "general").slice(0, 80),
            },
            android: {
              priority: "high",
              notification: { channel_id: "naukrinext_alerts", sound: "default" },
            },
          },
        }),
      });
      if (resp.ok) {
        sent++;
      } else {
        const errText = await resp.text();
        console.error(`FCM send failed (${resp.status}) for token row ${row.id}: ${errText.slice(0, 500)}`);
        failed++;
        // INVALID_ARGUMENT can indicate a malformed message; only prune a token when
        // FCM explicitly says the registration is no longer valid.
        if (errText.includes("UNREGISTERED")) {
          staleIds.push(row.id);
        }
      }
    }

    if (staleIds.length > 0) {
      await adminClient.from("user_fcm_tokens").delete().in("id", staleIds);
    }

    return jsonResponse(
      { ok: failed === 0, sent, failed, pruned: staleIds.length },
      failed === 0 ? 200 : 502,
    );
  } catch (err) {
    console.error("send-fcm-notification error", err);
    return jsonResponse({ error: "Push dispatch failed" }, 500);
  }
});
