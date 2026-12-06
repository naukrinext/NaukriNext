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
      return new Response(JSON.stringify({ error: "Missing Authorization header" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const uid = userData.user.id;
    const { job_id, resume_id, custom_resume_text } = await req.json();
    const numericJobId = Number(job_id);
    if (!Number.isInteger(numericJobId) || numericJobId <= 0) {
      return new Response(JSON.stringify({ error: "Valid positive integer job_id is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: job, error: jobErr } = await userClient
      .from("jobs")
      .select("id, title, must_have_skills, good_to_have_skills, exp_min_months, exp_max_months, description_md, responsibilities_md, notice_period_max_days, buyout_supported")
      .eq("id", job_id)
      .single();

    if (jobErr || !job) {
      return new Response(JSON.stringify({ error: "Job not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: cp } = await userClient
      .from("candidate_profiles")
      .select("headline, summary, skills_flat, total_experience_months, notice_period_days, notice_buyout_negotiable")
      .eq("user_id", uid)
      .maybeSingle();

    const { data: skillsRows } = await userClient
      .from("candidate_skills")
      .select("skill_name")
      .eq("user_id", uid);

    let resumeText = String(custom_resume_text ?? "").trim().slice(0, 50000);
    let resumeLabel = "Profile Summary";

    // Look up explicit resume OR default resume from candidate_resumes
    let resQuery = userClient
      .from("candidate_resumes")
      .select("id, title, file_name, storage_path, parsed_text")
      .eq("user_id", uid);

    if (resume_id) {
      resQuery = resQuery.eq("id", resume_id);
    } else {
      resQuery = resQuery.order("is_default", { ascending: false }).order("id", { ascending: false }).limit(1);
    }

    const { data: resRow } = await resQuery.maybeSingle();
    if (resRow) {
      resumeLabel = `${resRow.title} (${resRow.file_name})`;
      if (!resumeText) {
        resumeText = String(resRow.parsed_text ?? "").trim();
        if (resumeText.length < 30 && resRow.storage_path) {
          const { data: blob } = await userClient.storage.from("resumes").download(resRow.storage_path);
          if (blob) {
            const bytes = new Uint8Array(await blob.arrayBuffer());
            const extracted = await extractTextFromResumeBytes(bytes, resRow.file_name);
            if (extracted.length > resumeText.length) {
              resumeText = extracted;
              await userClient
                .from("candidate_resumes")
                .update({ parsed_text: resumeText.slice(0, 30000) })
                .eq("id", resRow.id)
                .eq("user_id", uid);
            }
          }
        }
      }
    }

    const candidateCorpus = [
      cp?.headline ?? "",
      cp?.summary ?? "",
      cp?.skills_flat ?? "",
      ...(skillsRows ?? []).map((s: { skill_name: string }) => s.skill_name),
      resumeText,
    ]
      .join(" ");

    const mustHave: string[] = job.must_have_skills ?? [];
    const goodToHave: string[] = job.good_to_have_skills ?? [];

    const matchedMust = mustHave.filter((s) => matchSkillTerm(candidateCorpus, s));
    const missingMust = mustHave.filter((s) => !matchSkillTerm(candidateCorpus, s));
    const matchedGood = goodToHave.filter((s) => matchSkillTerm(candidateCorpus, s));
    const missingGood = goodToHave.filter((s) => !matchSkillTerm(candidateCorpus, s));

    const mustScore = mustHave.length > 0 ? Math.round((matchedMust.length / mustHave.length) * 55) : 45;
    const goodScore = goodToHave.length > 0 ? Math.round((matchedGood.length / goodToHave.length) * 15) : 12;

    const expMonths = cp?.total_experience_months ?? 0;
    const expFit =
      expMonths >= job.exp_min_months && expMonths <= job.exp_max_months
        ? 15
        : expMonths > job.exp_max_months
        ? 12
        : 6;

    const hasNumbers = /\b\d+(%|\+|x|k|lpa|ms|m)\b/i.test(candidateCorpus);
    const impactScore = hasNumbers ? 15 : 7;

    const totalScore = Math.min(100, Math.max(18, mustScore + goodScore + expFit + impactScore));

    const suggestions: string[] = [];
    if (!resRow) {
      suggestions.push("Upload a PDF/DOCX resume in My Profile so the ATS scorer analyzes your full resume text.");
    } else if (resumeText.length < 30) {
      suggestions.push("Uploaded file appears image-only (scanned PDF). Export text-selectable PDF or add highlights to Profile Summary.");
    }
    if (missingMust.length > 0) {
      suggestions.push(`Add verified project or work bullets demonstrating: ${missingMust.join(", ")}.`);
    }
    if (missingGood.length > 0) {
      suggestions.push(`Bonus ATS boost: include exposure to ${missingGood.slice(0, 3).join(", ")}.`);
    }
    if (!hasNumbers) {
      suggestions.push("Quantify achievements with metrics (e.g., 'Reduced latency by 35%' or 'Scaled to 100k+ MAU').");
    }
    if (cp && cp.notice_period_days > job.notice_period_max_days && !job.buyout_supported) {
      suggestions.push(`Notice period (${cp.notice_period_days}d) exceeds job target (${job.notice_period_max_days}d); highlight negotiability in your cover note.`);
    }

    return new Response(
      JSON.stringify({
        ats_score: totalScore,
        resume_source: resumeLabel,
        resume_word_count: resumeText ? resumeText.split(/\s+/).length : 0,
        matched_must_have: matchedMust,
        missing_must_have: missingMust,
        matched_good_to_have: matchedGood,
        missing_good_to_have: missingGood,
        experience_fit: expFit >= 12 ? "Strong Match" : "Partial Match",
        quantified_impact_detected: hasNumbers,
        suggestions,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (err) {
    console.error("analyze-ats-match error", err);
    return new Response(JSON.stringify({ error: "ATS analysis could not be completed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
