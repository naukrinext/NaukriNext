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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Missing Authorization header" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    const callerClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const { data: userRes, error: userErr } = await callerClient.auth.getUser();
    if (userErr || !userRes.user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const uid = userRes.user.id;
    const body = await req.json().catch(() => ({}));
    if (body?.confirm !== true) {
      return jsonResponse({ error: "Explicit confirmation is required" }, 400);
    }

    // Prevent accidental deletion of platform super_admin accounts via mobile self-service
    const { data: roles } = await adminClient
      .from("user_roles")
      .select("role")
      .eq("user_id", uid);
    const isAdminAccount = (roles ?? []).some((r: { role: string }) =>
      ["super_admin", "admin"].includes(r.role),
    );
    if (isAdminAccount) {
      return jsonResponse(
        { error: "Admin accounts must be transferred or removed via Governance Ops." },
        403,
      );
    }

    // Delete user-owned storage objects in avatars and resumes
    for (const bucket of ["avatars", "resumes", "profile-videos"]) {
      const { data: files } = await adminClient.storage.from(bucket).list(uid, { limit: 100 });
      if (files && files.length > 0) {
        const paths = files.map((f) => `${uid}/${f.name}`);
        await adminClient.storage.from(bucket).remove(paths);
      }
    }

    // Clean up FCM tokens & delete auth user (cascades profiles, candidate_profiles, etc.)
    await adminClient.from("user_fcm_tokens").delete().eq("user_id", uid);
    const { error: delErr } = await adminClient.auth.admin.deleteUser(uid);
    if (delErr) {
      console.error("deleteUser error", delErr);
      return jsonResponse({ error: "Could not complete account deletion" }, 500);
    }

    return jsonResponse({ ok: true, deleted_user_id: uid });
  } catch (err) {
    console.error("delete-my-account error", err);
    return jsonResponse({ error: "Internal server error" }, 500);
  }
});
