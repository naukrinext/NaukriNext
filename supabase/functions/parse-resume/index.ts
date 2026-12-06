import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { extractTextFromResumeBytes, matchSkillTerm } from "./resume_extractor.ts";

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
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const client = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: authUser, error: authErr } = await client.auth.getUser();
    if (authErr || !authUser.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const uid = authUser.user.id;
    const body = await req.json();
    const { resume_id, storage_path, raw_text, apply_to_profile = true } = body ?? {};

    let textInput = String(raw_text ?? "").trim().slice(0, 50000);
    let resolvedPath = String(storage_path ?? "").trim();
    if (resolvedPath.includes("..") || (resolvedPath && !resolvedPath.startsWith(`${uid}/`))) {
      return new Response(JSON.stringify({ error: "Forbidden storage object path" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    let fileName = resolvedPath.split("/").pop() ?? "resume.pdf";

    if (resume_id && (!resolvedPath || !textInput)) {
      const { data: resRow } = await client
        .from("candidate_resumes")
        .select("storage_path, file_name, parsed_text")
        .eq("id", resume_id)
        .eq("user_id", uid)
        .maybeSingle();
      if (resRow) {
        resolvedPath = resolvedPath || resRow.storage_path || "";
        fileName = resRow.file_name || fileName;
        if (!textInput && resRow.parsed_text) {
          textInput = resRow.parsed_text;
        }
      }
    }

    // Download binary from private Supabase Storage bucket `resumes` if raw_text was not pasted
    if (textInput.length < 30 && resolvedPath) {
      const { data: blob, error: dlErr } = await client.storage.from("resumes").download(resolvedPath);
      if (!dlErr && blob) {
        if (blob.size > 8 * 1024 * 1024) {
          return new Response(JSON.stringify({ error: "Resume exceeds 8 MB parsing limit" }), {
            status: 413,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          });
        }
        const bytes = new Uint8Array(await blob.arrayBuffer());
        const extracted = await extractTextFromResumeBytes(bytes, fileName);
        if (extracted.length > textInput.length) {
          textInput = extracted;
        }
      }
    }

    const { data: skillsCatalog } = await client
      .from("skills_master")
      .select("id, name, aliases")
      .eq("is_active", true);

    const detectedSkills: { id: number; name: string }[] = [];
    for (const sk of skillsCatalog ?? []) {
      const candidates = [sk.name, ...(sk.aliases ?? [])];
      if (candidates.some((term: string) => matchSkillTerm(textInput, term))) {
        detectedSkills.push({ id: sk.id, name: sk.name });
      }
    }

    // Detect Experience Years from explicit phrases OR employment date ranges
    let detectedYears: number | null = null;
    const yoeMatch = textInput.match(/(\d+(?:\.\d+)?)\s*\+?\s*(?:years?|yrs?)(?:\s+of\s+experience)?/i);
    if (yoeMatch) {
      detectedYears = Math.min(35, Math.round(parseFloat(yoeMatch[1])));
    } else {
      const yearMatches = [...textInput.matchAll(/\b(20\d{2}|199\d)\b/g)].map((m) => parseInt(m[1], 10));
      if (yearMatches.length >= 2) {
        const minYr = Math.min(...yearMatches);
        const maxYr = Math.max(...yearMatches, new Date().getFullYear());
        const diff = maxYr - minYr;
        if (diff >= 1 && diff <= 25) detectedYears = diff;
      }
    }

    const emailMatch = textInput.match(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i);
    const phoneMatch = textInput.match(/(?:\+91[\s-]?)?[6-9]\d{9}\b/);

    const topSkillNames = detectedSkills.slice(0, 5).map((s) => s.name);
    const suggestedHeadline = topSkillNames.length > 0
      ? `${detectedYears != null && detectedYears > 0 ? `${detectedYears}+ Yrs · ` : ""}${topSkillNames.join(" | ")}`
      : "";

    const parsedJson = {
      detected_skills: detectedSkills.map((s) => s.name),
      detected_years: detectedYears,
      detected_email: emailMatch ? emailMatch[0] : null,
      detected_phone: phoneMatch ? phoneMatch[0] : null,
      suggested_headline: suggestedHeadline,
      extracted_preview: textInput.slice(0, 600),
      word_count: textInput ? textInput.split(/\s+/).length : 0,
    };

    if (resume_id) {
      await client
        .from("candidate_resumes")
        .update({
          parsed_text: textInput.slice(0, 30000),
          parsed_json: parsedJson,
        })
        .eq("id", resume_id)
        .eq("user_id", uid);
    }

    // Optionally sync extracted skills & missing profile fields directly into candidate profile
    if (apply_to_profile && detectedSkills.length > 0) {
      for (const sk of detectedSkills) {
        await client.from("candidate_skills").upsert(
          {
            user_id: uid,
            skill_id: sk.id,
            skill_name: sk.name,
            proficiency: "intermediate",
          },
          { onConflict: "user_id,skill_name" },
        );
      }

      const { data: existingCp } = await client
        .from("candidate_profiles")
        .select("headline, total_experience_months")
        .eq("user_id", uid)
        .maybeSingle();

      const cpPatch: Record<string, unknown> = {
        profile_refreshed_at: new Date().toISOString(),
      };
      if (existingCp && (!existingCp.headline || existingCp.headline.trim() === "") && suggestedHeadline) {
        cpPatch.headline = suggestedHeadline;
      }
      if (existingCp && (existingCp.total_experience_months ?? 0) === 0 && detectedYears != null && detectedYears > 0) {
        cpPatch.total_experience_months = detectedYears * 12;
      }
      await client.from("candidate_profiles").update(cpPatch).eq("user_id", uid);
    }

    return new Response(JSON.stringify(parsedJson), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("parse-resume error", err);
    return new Response(JSON.stringify({ error: "Resume parsing failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
