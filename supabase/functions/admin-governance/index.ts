import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "X-Content-Type-Options": "nosniff",
};

const VALID_ACCOUNT_STATUSES = new Set(["active", "suspended"]);
const VALID_STAFF_ROLES = new Set([
  "admin",
  "kyc_officer",
  "moderator",
  "finance_admin",
  "taxonomy_editor",
  "support_agent",
]);

function jsonResponse(payload: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Missing Authorization" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    const callerClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const { data: userRes, error: userErr } = await callerClient.auth.getUser();
    if (userErr || !userRes.user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const callerId = userRes.user.id;
    const body = await req.json();
    const { action, target_user_id, status, reason, role, grant } = body ?? {};

    if (action === "bootstrap_first_admin") {
      return jsonResponse(
        { error: "Self-service admin claiming is disabled. Provision admin roles directly in Supabase." },
        403,
      );
    }

    const { data: callerRoles } = await adminClient
      .from("user_roles")
      .select("role")
      .eq("user_id", callerId);
    const rolesArr = (callerRoles ?? []).map((r: { role: string }) => r.role);
    const isAdmin = rolesArr.some((r) =>
      ["super_admin", "admin", "support_agent", "moderator", "kyc_officer", "finance_admin"].includes(r),
    );
    const isSuperAdmin = rolesArr.includes("super_admin");
    const isSeniorAdmin = isSuperAdmin || rolesArr.includes("admin");

    if (!isAdmin) {
      return jsonResponse({ error: "Forbidden: Admin privilege required" }, 403);
    }

    if (target_user_id && target_user_id === callerId) {
      return jsonResponse({ error: "Forbidden: Cannot execute destructive governance against your own account" }, 400);
    }

    if (target_user_id) {
      const { data: targetRoles } = await adminClient
        .from("user_roles")
        .select("role")
        .eq("user_id", target_user_id);
      const targetIsSuperAdmin = (targetRoles ?? []).some((r: { role: string }) => r.role === "super_admin");
      if (targetIsSuperAdmin && !isSuperAdmin) {
        return jsonResponse({ error: "Forbidden: Only Super Admin can modify a Super Admin account" }, 403);
      }
    }

    if (action === "set_account_status" && target_user_id) {
      if (!VALID_ACCOUNT_STATUSES.has(String(status))) {
        return jsonResponse({ error: "Invalid account status" }, 400);
      }
      await adminClient.from("profiles").update({ account_status: status }).eq("id", target_user_id);
      if (status === "suspended") {
        await adminClient.auth.admin.signOut(target_user_id, "global");
      }
      await adminClient.from("admin_audit_logs").insert({
        actor_id: callerId,
        action: "set_account_status",
        entity_type: "user",
        entity_id: target_user_id,
        reason: String(reason ?? "").slice(0, 500),
        diff_after: { account_status: status },
      });
      return jsonResponse({ ok: true });
    }

    if (action === "dpdp_anonymize" && target_user_id) {
      if (!isSeniorAdmin) {
        return jsonResponse({ error: "Forbidden: Senior Admin required for DPDP erasure" }, 403);
      }
      await adminClient.from("profiles").update({
        full_name: "Deleted User",
        email: `anonymized-${String(target_user_id).slice(0, 8)}@deleted.local`,
        phone: null,
        avatar_url: null,
        account_status: "anonymized",
      }).eq("id", target_user_id);
      await adminClient.from("candidate_profiles").update({
        headline: "",
        summary: "",
        visibility_mode: "stealth",
        job_search_status: "not_looking",
      }).eq("user_id", target_user_id);
      await adminClient.auth.admin.signOut(target_user_id, "global");
      await adminClient.from("admin_audit_logs").insert({
        actor_id: callerId,
        action: "dpdp_anonymize",
        entity_type: "user",
        entity_id: target_user_id,
        reason: String(reason ?? "DPDP/GDPR erasure request").slice(0, 500),
      });
      return jsonResponse({ ok: true });
    }

    if (action === "set_user_role" && target_user_id && role) {
      if (!isSuperAdmin) {
        return jsonResponse({ error: "Super Admin required" }, 403);
      }
      const cleanRole = String(role);
      if (!VALID_STAFF_ROLES.has(cleanRole)) {
        return jsonResponse({ error: "Invalid assignable staff role" }, 400);
      }
      if (grant) {
        await adminClient.from("user_roles").upsert(
          { user_id: target_user_id, role: cleanRole, granted_by: callerId },
          { onConflict: "user_id,role" },
        );
      } else {
        await adminClient.from("user_roles").delete().eq("user_id", target_user_id).eq("role", cleanRole);
      }
      await adminClient.from("admin_audit_logs").insert({
        actor_id: callerId,
        action: "set_user_role",
        entity_type: "user",
        entity_id: target_user_id,
        reason: String(reason ?? "").slice(0, 500),
        diff_after: { role: cleanRole, grant: Boolean(grant) },
      });
      return jsonResponse({ ok: true });
    }

    return jsonResponse({ error: "Unknown action" }, 400);
  } catch (err) {
    console.error("admin-governance error", err);
    return jsonResponse({ error: "Internal governance operation failed" }, 500);
  }
});
