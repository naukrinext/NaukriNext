import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "Missing Authorization" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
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
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const callerId = userRes.user.id;
    const body = await req.json();
    const { action, target_user_id, status, reason, role, grant } = body;

    if (action === "bootstrap_first_admin") {
      return new Response(JSON.stringify({ error: "Self-service admin claiming is disabled. Provision admin roles directly in Supabase." }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Verify caller has admin privilege
    const { data: callerRoles } = await adminClient
      .from("user_roles")
      .select("role")
      .eq("user_id", callerId);
    const rolesArr = (callerRoles ?? []).map((r: { role: string }) => r.role);
    const isAdmin = rolesArr.some((r) => ["super_admin", "admin", "support_agent", "moderator", "kyc_officer", "finance_admin"].includes(r));
    if (!isAdmin) {
      return new Response(JSON.stringify({ error: "Forbidden: Admin privilege required" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "set_account_status" && target_user_id) {
      await adminClient.from("profiles").update({ account_status: status }).eq("id", target_user_id);
      if (status === "suspended") {
        await adminClient.auth.admin.signOut(target_user_id, "global");
      }
      await adminClient.from("admin_audit_logs").insert({
        actor_id: callerId,
        action: "set_account_status",
        entity_type: "user",
        entity_id: target_user_id,
        reason: reason ?? "",
        diff_after: { account_status: status },
      });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "dpdp_anonymize" && target_user_id) {
      await adminClient.from("profiles").update({
        full_name: "Deleted User",
        email: `anonymized-${target_user_id.slice(0, 8)}@deleted.local`,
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
        reason: reason ?? "DPDP/GDPR erasure request",
      });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (action === "set_user_role" && target_user_id && role) {
      if (!rolesArr.includes("super_admin")) {
        return new Response(JSON.stringify({ error: "Super Admin required" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (grant) {
        await adminClient.from("user_roles").upsert({ user_id: target_user_id, role, granted_by: callerId }, { onConflict: "user_id,role" });
      } else {
        await adminClient.from("user_roles").delete().eq("user_id", target_user_id).eq("role", role);
      }
      await adminClient.from("admin_audit_logs").insert({
        actor_id: callerId,
        action: "set_user_role",
        entity_type: "user",
        entity_id: target_user_id,
        reason: reason ?? "",
        diff_after: { role, grant },
      });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
