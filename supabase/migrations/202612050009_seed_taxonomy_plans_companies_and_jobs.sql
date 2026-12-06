-- 0009_seed_taxonomy_plans_companies_and_jobs.sql
-- Additional Interview/Role RPCs + Rich Master Taxonomy, Plans, CMS Minis, Assessments, Verified Orgs & Jobs

-- Atomic Interview Self-Serve Slot Picker (Candidate confirms 1 of 3 proposed slots)
CREATE OR REPLACE FUNCTION public.pick_interview_slot(p_interview_id bigint, p_slot_index int)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  iv_rec record;
  chosen jsonb;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO iv_rec FROM public.interviews WHERE id = p_interview_id AND candidate_id = uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'Interview not found'; END IF;

  chosen := iv_rec.proposed_slots -> p_slot_index;
  IF chosen IS NULL THEN RAISE EXCEPTION 'Invalid slot selected'; END IF;

  UPDATE public.interviews
  SET confirmed_start_at = (chosen ->> 'start_at')::timestamptz,
      confirmed_end_at = (chosen ->> 'end_at')::timestamptz,
      status = 'confirmed'
  WHERE id = p_interview_id;

  INSERT INTO public.application_events (application_id, from_stage, to_stage, actor_id, actor_role, note, is_candidate_visible)
  VALUES (iv_rec.application_id, 'shortlisted', 'tech_round', uid, 'seeker', 'Candidate confirmed interview slot', true);

  IF iv_rec.created_by IS NOT NULL THEN
    INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
    VALUES (iv_rec.created_by, 'interview_confirmed', 'Interview slot confirmed', iv_rec.round_title || ' confirmed by candidate', '/recruiter/interviews', jsonb_build_object('interview_id', p_interview_id));
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_set_user_role(p_user_id uuid, p_role text, p_grant boolean DEFAULT true)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
BEGIN
  IF NOT (SELECT private.has_admin_role(ARRAY['super_admin'])) THEN
    RAISE EXCEPTION 'Only Super Admin can modify RBAC roles';
  END IF;

  IF p_grant THEN
    INSERT INTO public.user_roles (user_id, role, granted_by)
    VALUES (p_user_id, p_role, uid)
    ON CONFLICT (user_id, role) DO NOTHING;
  ELSE
    DELETE FROM public.user_roles WHERE user_id = p_user_id AND role = p_role;
  END IF;

  INSERT INTO public.admin_audit_logs (actor_id, action, entity_type, entity_id, reason, diff_after)
  VALUES (uid, 'admin_set_user_role', 'user', p_user_id::text, CASE WHEN p_grant THEN 'Granted ' ELSE 'Revoked ' END || p_role, jsonb_build_object('role', p_role, 'grant', p_grant));
END;
$$;

REVOKE ALL ON FUNCTION public.pick_interview_slot(bigint, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pick_interview_slot(bigint, int) TO authenticated;
REVOKE ALL ON FUNCTION public.admin_set_user_role(uuid, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_set_user_role(uuid, text, boolean) TO authenticated;

-- Seed Skills Master
INSERT INTO public.skills_master (name, slug, category, aliases) VALUES
  ('Flutter', 'flutter', 'Mobile', ARRAY['flutter sdk', 'flutter web']),
  ('Dart', 'dart', 'Mobile', ARRAY['dart language']),
  ('Supabase', 'supabase', 'Backend', ARRAY['postgrest', 'supabase auth']),
  ('PostgreSQL', 'postgresql', 'Database', ARRAY['postgres', 'psql', 'plpgsql']),
  ('React', 'react', 'Frontend', ARRAY['reactjs', 'react.js']),
  ('TypeScript', 'typescript', 'Frontend', ARRAY['ts']),
  ('Node.js', 'nodejs', 'Backend', ARRAY['node', 'express']),
  ('Python', 'python', 'Backend', ARRAY['py', 'fastapi', 'django']),
  ('Java', 'java', 'Backend', ARRAY['spring boot', 'j2ee']),
  ('Kotlin', 'kotlin', 'Mobile', ARRAY['android kotlin', 'jetpack compose']),
  ('Swift', 'swift', 'Mobile', ARRAY['ios swift', 'swiftui']),
  ('Kubernetes', 'kubernetes', 'DevOps', ARRAY['k8s', 'kube']),
  ('Docker', 'docker', 'DevOps', ARRAY['containers']),
  ('AWS', 'aws', 'Cloud', ARRAY['amazon web services', 'ec2', 's3']),
  ('Google Cloud', 'gcp', 'Cloud', ARRAY['google cloud platform', 'bigquery']),
  ('System Design', 'system-design', 'Architecture', ARRAY['distributed systems', 'hld', 'lld']),
  ('SQL', 'sql', 'Database', ARRAY['t-sql', 'mysql']),
  ('Machine Learning', 'machine-learning', 'AI/ML', ARRAY['ml', 'scikit-learn']),
  ('Generative AI', 'generative-ai', 'AI/ML', ARRAY['llm', 'rag', 'genai']),
  ('Product Management', 'product-management', 'Product', ARRAY['pm', 'product strategy', 'prd']),
  ('UI/UX Design', 'ui-ux-design', 'Design', ARRAY['figma', 'product design']),
  ('Data Analytics', 'data-analytics', 'Data', ARRAY['power bi', 'tableau', 'excel']),
  ('B2B SaaS Sales', 'b2b-saas-sales', 'Sales', ARRAY['enterprise sales', 'account executive']),
  ('Financial Modeling', 'financial-modeling', 'Finance', ARRAY['fp&a', 'valuation']),
  ('Talent Acquisition', 'talent-acquisition', 'HR', ARRAY['technical recruiting', 'sourcing']),
  ('Next.js', 'nextjs', 'Frontend', ARRAY['next']),
  ('Go', 'golang', 'Backend', ARRAY['go language']),
  ('Redis', 'redis', 'Database', ARRAY['caching']),
  ('GraphQL', 'graphql', 'Backend', ARRAY['apollo']),
  ('CI/CD', 'cicd', 'DevOps', ARRAY['github actions', 'jenkins'])
ON CONFLICT (slug) DO NOTHING;

-- Seed Locations Master
INSERT INTO public.locations_master (city, state, country, metro_cluster, is_popular) VALUES
  ('Bengaluru', 'Karnataka', 'India', 'Bengaluru', true),
  ('Hyderabad', 'Telangana', 'India', 'Hyderabad', true),
  ('Pune', 'Maharashtra', 'India', 'Pune', true),
  ('Mumbai', 'Maharashtra', 'India', 'Mumbai MMR', true),
  ('Gurugram', 'Haryana', 'India', 'Delhi NCR', true),
  ('Noida', 'Uttar Pradesh', 'India', 'Delhi NCR', true),
  ('New Delhi', 'Delhi', 'India', 'Delhi NCR', true),
  ('Chennai', 'Tamil Nadu', 'India', 'Chennai', true),
  ('Kolkata', 'West Bengal', 'India', 'Kolkata', true),
  ('Ahmedabad', 'Gujarat', 'India', 'Ahmedabad', true),
  ('Jaipur', 'Rajasthan', 'India', 'Jaipur', false),
  ('Kochi', 'Kerala', 'India', 'Kochi', false),
  ('Indore', 'Madhya Pradesh', 'India', 'Indore', false),
  ('Chandigarh', 'Chandigarh', 'India', 'Chandigarh', false),
  ('Remote', 'Anywhere', 'Global', 'Remote', true)
ON CONFLICT (city, state, country) DO NOTHING;

-- Seed Industries, Departments, Roles & Institutes
INSERT INTO public.industries_master (name, slug) VALUES
  ('IT Services & Consulting', 'it-services'),
  ('Software Product & SaaS', 'software-saas'),
  ('FinTech & Banking', 'fintech-banking'),
  ('E-Commerce & Retail', 'ecommerce-retail'),
  ('AI & DeepTech', 'ai-deeptech'),
  ('HealthTech & Pharma', 'healthtech'),
  ('EdTech', 'edtech'),
  ('Telecom & Media', 'telecom-media'),
  ('Manufacturing & EV', 'manufacturing-ev')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.departments_master (name, slug) VALUES
  ('Engineering - Software & QA', 'engineering'),
  ('Data Science & Analytics', 'data-science'),
  ('Product Management', 'product'),
  ('UX, Design & Architecture', 'design'),
  ('Sales & Business Development', 'sales'),
  ('Human Resources', 'hr'),
  ('Finance & Accounting', 'finance'),
  ('DevOps & Cloud Security', 'devops-security'),
  ('Marketing & Growth', 'marketing')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.institutes_master (name, city, tier) VALUES
  ('IIT Bombay', 'Mumbai', 'tier_1'),
  ('IIT Delhi', 'New Delhi', 'tier_1'),
  ('IIT Madras', 'Chennai', 'tier_1'),
  ('IIT Kanpur', 'Kanpur', 'tier_1'),
  ('IIT Kharagpur', 'Kharagpur', 'tier_1'),
  ('BITS Pilani', 'Pilani', 'tier_1'),
  ('IIM Ahmedabad', 'Ahmedabad', 'tier_1'),
  ('IIM Bangalore', 'Bengaluru', 'tier_1'),
  ('NIT Trichy', 'Tiruchirappalli', 'tier_1'),
  ('IIIT Hyderabad', 'Hyderabad', 'tier_1'),
  ('VIT Vellore', 'Vellore', 'tier_2'),
  ('SRM Institute of Science & Technology', 'Chennai', 'tier_2'),
  ('Delhi Technological University (DTU)', 'New Delhi', 'tier_1')
ON CONFLICT (name) DO NOTHING;

-- Seed Subscription Plans & FastForward Packs
INSERT INTO public.subscription_plans (code, name, audience, tier, price_inr, price_usd, duration_days, quotas, features, is_popular, sort_order) VALUES
  ('REC_STARTER', 'Starter Hiring Pack', 'recruiter', 'starter', 4999, 69, 30,
   '{"job_post": 10, "hot_vacancy": 2, "resdex_unlock": 50, "nvite": 100, "ai_match": 50}'::jsonb,
   ARRAY['10 Active Job Postings', '2 Hot Vacancy Boosts', '50 Resdex Contact Unlocks', '100 Bulk NVites', 'ATS Kanban + Split Inspector'],
   false, 1),
  ('REC_GROWTH', 'Growth Resdex Suite', 'recruiter', 'growth', 14999, 189, 90,
   '{"job_post": 35, "hot_vacancy": 8, "resdex_unlock": 250, "nvite": 500, "ai_match": 300}'::jsonb,
   ARRAY['35 Job Postings (90 Days)', '8 Hot Vacancies', '250 Resdex Unlocks', '500 Bulk NVites', 'AI REX Semantic Ranking', 'Multi-Round Scorecards & Vendor Portal'],
   true, 2),
  ('REC_ENTERPRISE', 'Enterprise AI Hiring Cloud', 'recruiter', 'enterprise', 39999, 499, 180,
   '{"job_post": 150, "hot_vacancy": 30, "resdex_unlock": 1200, "nvite": 2500, "ai_match": 1500}'::jsonb,
   ARRAY['150 Job Postings', '30 Hot Vacancies', '1200 Resdex Unlocks', '2500 NVites', 'Unlimited Team Seats & Offer Approvals', 'Dedicated QR Walk-In Drives'],
   false, 3),
  ('FF_SPOTLIGHT', 'FastForward Resume Spotlight', 'seeker', 'spotlight', 999, 15, 30,
   '{"spotlight_days": 30, "priority_credits": 10, "recruiter_connect_credits": 5}'::jsonb,
   ARRAY['3x Resdex Search Ranking Boost', 'Featured Candidate Tag for 30 Days', '+10 Priority Applicant Boosts', '+5 Direct Recruiter Connections'],
   true, 4)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.promo_codes (code, discount_pct, audience, max_uses) VALUES
  ('NAUKRI20', 20.00, 'all', 500),
  ('HIRING50', 50.00, 'recruiter', 100)
ON CONFLICT (code) DO NOTHING;

-- Seed Feature Flags & System Settings
INSERT INTO public.system_settings (key, value, description) VALUES
  ('feature_flags', '{"enable_ai_ats_scorer": true, "enable_video_intros": true, "enable_qr_drives": true, "enable_ai_mock_interview": true, "maintenance_mode": false}'::jsonb, 'Platform dynamic feature toggles'),
  ('hiring_pulse_thresholds', '{"fast_reply_hours": 48, "ghost_job_warn_days": 14}'::jsonb, 'Anti-ghost job pulse thresholds')
ON CONFLICT (key) DO NOTHING;

-- Seed CMS Minis, Career News, Campus Contests & Webinars
INSERT INTO public.cms_minis_banners (kind, title, subtitle, body_md, tag, action_route, sort_order) VALUES
  ('mini_news', 'Flutter & Cross-Platform Hiring Surges 34% in 2026', 'Product & Fintech startups are standardizing mobile + web teams on single Flutter stacks.', 'Demand for engineers skilled in Flutter, Dart, Supabase, and clean state management rose 34% YoY across Bengaluru, Hyderabad, and Remote mandates.', 'Market Pulse', '/seeker/search', 1),
  ('mini_news', 'Notice Period Buyouts Become Standard for Immediate Joiners', '42% of Growth-stage companies now reimburse up to 45 days of notice buyout.', 'Use the new Buyout Negotiable flag on your Naukri Next profile to match directly with fast-hiring recruiters.', 'Salary & Policy', '/seeker/profile', 2),
  ('mini_news', 'PostgreSQL + Supabase Skills Top Backend Compensation Charts', 'Full-stack engineers shipping RLS-hardened Postgres architectures command 22% higher median CTC.', 'Earn a Verified SQL & Postgres Badge in Skill Assessments to jump to the top of Resdex.', 'Tech Careers', '/seeker/assessments', 3),
  ('campus_contest', 'Naukri Campus CodeSprint 2026 — ₹5L Prize + Pre-Placement Interviews', 'Open to 2026 & 2027 graduates across B.Tech, MCA & M.Sc CS.', 'Solve 3 real-world DSA & SQL challenges in 90 minutes to unlock fast-track PPIs with 18 verified product companies.', 'Campus Contest', '/seeker/assessments', 4),
  ('webinar', 'Mastering System Design & Salary Negotiation for 2026 Offers', 'Live session with Principal Engineers & Compensation Advisors.', 'Learn how to benchmark Fixed vs Variable vs ESOP components using the Naukri Next Offer Vault Calculator.', 'Live Webinar', '/seeker/offer-vault', 5);

-- Seed Skill Assessments (Interactive Quizzes)
INSERT INTO public.skill_assessments (skill_name, title, description, difficulty, duration_minutes, pass_score_pct, questions) VALUES
  ('Flutter', 'Flutter & Dart Production Architecture', 'Tests Riverpod/Bloc patterns, responsive layouts, performance profiling, and async streams.', 'intermediate', 10, 70,
   '[
     {"id": 1, "q": "Which widget allows building distinct Mobile, Tablet, and Desktop layouts based on available parent constraints?", "options": ["MediaQuery.boldText", "LayoutBuilder", "SizedBox.shrink", "IgnorePointer"], "answer_index": 1},
     {"id": 2, "q": "Why should heavy JSON parsing or PDF processing avoid running synchronously on the UI isolate?", "options": ["It breaks Hot Reload", "It drops frames above the 16ms/8ms frame budget", "Dart disallows List<dynamic> on main isolate", "It disables Riverpod"], "answer_index": 1},
     {"id": 3, "q": "In Supabase Realtime with Flutter, which method cleans up an active channel when a widget disposes?", "options": ["supabase.removeChannel(channel)", "channel.pause()", "supabase.auth.signOut()", "Navigator.pop()"], "answer_index": 0},
     {"id": 4, "q": "Which constructor makes a Flutter Widget tree eligible for compile-time canonicalization and fewer rebuilds?", "options": ["factory", "const", "late", "external"], "answer_index": 1},
     {"id": 5, "q": "What does Keyset Cursor Pagination prevent compared to SQL OFFSET on deep job feeds?", "options": ["SSL errors", "Full table scans of skipped rows and duplicate shifts on live inserts", "UTF-8 truncation", "Missing fonts"], "answer_index": 1}
   ]'::jsonb),
  ('PostgreSQL', 'PostgreSQL, Indexing & Supabase RLS Mastery', 'Validates query tuning, tsvector full-text search, GIN indexes, and secure RLS design.', 'intermediate', 10, 70,
   '[
     {"id": 1, "q": "Why should auth.uid() be wrapped as (select auth.uid()) inside Postgres RLS policies?", "options": ["Syntax requirement for Postgres 17", "Allows Postgres InitPlan to cache the result once per statement instead of per row", "Grants anon access automatically", "Disables triggers"], "answer_index": 1},
     {"id": 2, "q": "Which claim in Supabase Auth is safe for RBAC authorization checks?", "options": ["user_metadata", "raw_app_meta_data / app_metadata", "display_name", "HTTP Referer"], "answer_index": 1},
     {"id": 3, "q": "Which index type accelerates tsvector full-text search across 1M+ job descriptions?", "options": ["B-Tree", "Hash", "GIN", "BRIN"], "answer_index": 2},
     {"id": 4, "q": "What does Storage upsert in Supabase require in terms of RLS policies?", "options": ["INSERT only", "INSERT + SELECT + UPDATE", "DELETE only", "Public bucket flag"], "answer_index": 1}
   ]'::jsonb),
  ('Product Management', 'Product Strategy, Metrics & Funnel Thinking', 'Assesses North Star metrics, prioritization frameworks, and marketplace liquidity.', 'intermediate', 10, 70,
   '[
     {"id": 1, "q": "Which metric best measures two-sided marketplace health on a recruitment platform?", "options": ["Total registered users", "Verified applications resulting in recruiter view/action within 72h", "App icon taps", "Email bounce count"], "answer_index": 1},
     {"id": 2, "q": "What problem does a Hiring Pulse (Response SLA) badge solve for candidates?", "options": ["Dark mode contrast", "Eliminates wasted effort on stale ghost jobs", "PDF font size", "Browser caching"], "answer_index": 1},
     {"id": 3, "q": "Which prioritization framework scores Reach, Impact, Confidence, and Effort?", "options": ["MoSCoW", "RICE", "Kano", "SWOT"], "answer_index": 1}
   ]'::jsonb),
  ('Python', 'Python Backend, Async & Data Processing', 'Covers data structures, concurrency, clean API design, and SQL optimization.', 'beginner', 10, 70,
   '[
     {"id": 1, "q": "What is the time complexity of checking key membership in a Python dict on average?", "options": ["O(n)", "O(log n)", "O(1)", "O(n log n)"], "answer_index": 2},
     {"id": 2, "q": "Which SQL clause helps avoid N+1 queries when fetching applications with job metadata?", "options": ["JOIN / LATERAL", "DISTINCT ON 1", "LIMIT 0", "TRUNCATE"], "answer_index": 0},
     {"id": 3, "q": "Why are parameterized SQL queries critical in backend code?", "options": ["Shorter logs", "Prevent SQL injection and enable plan caching", "Faster JSON formatting", "Enable CORS"], "answer_index": 1}
   ]'::jsonb);

-- Seed Verified Sample Organizations (realistic platform ecosystem)
INSERT INTO public.organizations (slug, name, legal_name, website_url, official_domain, is_agency, company_type, industry_name, headcount_range, hq_city, about, perks, kyc_status, verified_at, avg_rating, reviews_count, avg_response_hours, response_rate_pct) VALUES
  ('razorpay-fin', 'Razorpay Technologies', 'Razorpay Software Pvt Ltd', 'https://razorpay.com', 'razorpay.com', false, 'unicorn', 'FinTech & Banking', '1001-5000', 'Bengaluru',
   'India''s leading full-stack payments and business banking platform empowering millions of businesses.',
   ARRAY['Flexible Hybrid Work', 'Comprehensive Health Insurance', 'ESOP Ownership', 'Learning Budget ₹75k/yr', 'Mental Wellness Support'],
   'verified', now() - interval '90 days', 4.4, 2, 14.0, 92.0),
  ('zoho-cloud', 'Zoho Corporation', 'Zoho Corporation Pvt Ltd', 'https://zoho.com', 'zoho.com', false, 'indian_mnc', 'Software Product & SaaS', '10000+', 'Chennai',
   'Global software suite crafted in India serving over 100M users across 55+ enterprise applications.',
   ARRAY['Free Catered Meals', 'Zero Layoff Culture', 'On-Campus Sports & Gym', 'Relocation Assistance'],
   'verified', now() - interval '120 days', 4.5, 1, 18.0, 89.0),
  ('kredx-labs', 'KredX AI Labs', 'KredX Supply Chain Finance Pvt Ltd', 'https://kredx.com', 'kredx.com', false, 'startup', 'AI & DeepTech', '201-500', 'Bengaluru',
   'High-velocity AI-native fintech building real-time working capital and enterprise treasury workflows.',
   ARRAY['5-Day Hybrid', 'Performance Bonuses', 'Fast-Track Promotions', 'MacBook Pro M4'],
   'verified', now() - interval '45 days', 4.1, 1, 9.5, 95.0),
  ('accenture-global', 'Accenture India', 'Accenture Solutions Pvt Ltd', 'https://accenture.com', 'accenture.com', false, 'foreign_mnc', 'IT Services & Consulting', '10000+', 'Hyderabad',
   'Global professional services leader delivering cloud, data, and AI transformation at enterprise scale.',
   ARRAY['Global Mobility', 'Parent Insurance Cover', 'Certification Reimbursement', 'Hybrid Flexibility'],
   'verified', now() - interval '180 days', 4.0, 1, 36.0, 78.0),
  ('apex-talent-agency', 'Apex Executive Search', 'Apex Talent Partners LLP', 'https://apextalent.example.com', 'apextalent.example.com', true, 'agency', 'IT Services & Consulting', '51-200', 'Mumbai',
   'Verified specialist recruitment partner hiring senior product & engineering leadership for Series B+ startups.',
   ARRAY['Direct Hiring Manager Access', 'Zero Candidate Fee Guarantee'],
   'verified', now() - interval '30 days', 4.2, 0, 11.0, 91.0),
  ('novapay-pending', 'NovaPay Global Systems', 'NovaPay Global Pvt Ltd', 'https://novapay.example.com', 'novapay.example.com', false, 'startup', 'FinTech & Banking', '51-200', 'Pune',
   'Emerging cross-border B2B payment orchestration startup awaiting final KYC verification.',
   ARRAY['Remote First', 'Health Cover'],
   'pending', NULL, 0.0, 0, 24.0, 80.0)
ON CONFLICT (slug) DO NOTHING;

-- Seed Active Jobs Across All Formats (Hot Vacancy, Standard, Walk-In, Internship, Confidential)
INSERT INTO public.jobs (
  slug, organization_id, client_org_name, title, department_name, industry_name, role_category,
  job_type, employment_type, work_mode, exp_min_months, exp_max_months,
  salary_min, salary_max, hide_salary, openings_count, city_names,
  must_have_skills, good_to_have_skills, description_md, responsibilities_md,
  perks, diversity_tags, notice_period_max_days, buyout_supported, blind_hiring,
  status, applicants_count, views_count, last_recruiter_activity_at, published_at
)
SELECT
  v.slug, o.id, v.client_org_name, v.title, v.dept, v.ind, v.role_cat,
  v.job_type, v.emp_type, v.work_mode, v.exp_min, v.exp_max,
  v.sal_min, v.sal_max, v.hide_sal, v.openings, v.cities,
  v.must_skills, v.good_skills, v.desc_md, v.resp_md,
  v.perks, v.div_tags, v.notice_max, v.buyout, v.blind,
  'active', v.apps_cnt, v.views_cnt, now() - make_interval(hours => v.act_hrs), now() - make_interval(hours => v.pub_hrs)
FROM (
  VALUES
  ('razorpay-senior-flutter-architect', 'razorpay-fin', NULL, 'Senior Flutter & Supabase Architect', 'Engineering - Software & QA', 'FinTech & Banking', 'Mobile App Development',
   'hot_vacancy', 'full_time', 'hybrid', 36, 84, 2400000, 3800000, false, 3, ARRAY['Bengaluru', 'Remote'],
   ARRAY['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'System Design'], ARRAY['CI/CD', 'GraphQL', 'TypeScript'],
   'Lead our next-gen merchant mobile & web super-app serving 10M+ businesses using a unified responsive Flutter + Supabase architecture.',
   '- Architect responsive Mobile, Tablet & Desktop Flutter apps\n- Design RLS-hardened Postgres & Realtime workflows\n- Mentor 6+ product engineers',
   ARRAY['ESOPs', 'Hybrid', 'Buyout Supported'], ARRAY['Career Returners Welcome'], 60, true, false, 8, 240, 2, 4),

  ('kredx-fullstack-supabase-engineer', 'kredx-labs', NULL, 'Full Stack Engineer (Flutter + PostgreSQL)', 'Engineering - Software & QA', 'AI & DeepTech', 'Full Stack Development',
   'hot_vacancy', 'full_time', 'wfh', 24, 60, 1800000, 2800000, false, 2, ARRAY['Remote', 'Bengaluru'],
   ARRAY['Flutter', 'PostgreSQL', 'Supabase', 'TypeScript', 'SQL'], ARRAY['Node.js', 'Docker', 'Generative AI'],
   'Build real-time credit underwriting dashboards & mobile onboarding flows powered 100% by Flutter Web/Mobile and Supabase Edge Functions.',
   '- Ship responsive Flutter data grids & realtime notifications\n- Optimize Postgres FTS & vector search RPCs',
   ARRAY['100% Remote', 'M4 MacBook', 'Notice Buyout'], ARRAY[]::text[], 45, true, true, 5, 175, 1, 6),

  ('zoho-backend-postgres-engineer', 'zoho-cloud', NULL, 'Member Technical Staff — Distributed PostgreSQL', 'Engineering - Software & QA', 'Software Product & SaaS', 'Backend Development',
   'standard', 'full_time', 'wfo', 24, 72, 1600000, 2600000, false, 4, ARRAY['Chennai', 'Hyderabad'],
   ARRAY['PostgreSQL', 'Java', 'SQL', 'System Design'], ARRAY['Kubernetes', 'Redis', 'Go'],
   'Architect high-throughput multi-tenant database clusters powering Zoho''s flagship enterprise SaaS suite.',
   '- Tune Postgres partitioning, logical replication & query plans\n- Build fault-tolerant storage APIs',
   ARRAY['Free Meals', 'Campus Gym', 'Relocation'], ARRAY[]::text[], 90, false, false, 19, 412, 5, 18),

  ('razorpay-product-manager-payments', 'razorpay-fin', NULL, 'Senior Product Manager — Checkout & UPI', 'Product Management', 'FinTech & Banking', 'Product Management',
   'standard', 'full_time', 'hybrid', 48, 96, 3000000, 4500000, false, 1, ARRAY['Bengaluru'],
   ARRAY['Product Management', 'Data Analytics', 'SQL'], ARRAY['FinTech', 'System Design', 'Generative AI'],
   'Own conversion funnels and 1-click checkout experience processing billions in annualized TPV.',
   '- Define 0->1 merchant checkout roadmap\n- Partner with engineering & design across mobile/web',
   ARRAY['ESOPs', 'Learning Wallet'], ARRAY['Women in Tech'], 60, true, false, 14, 310, 3, 24),

  ('kredx-genai-python-engineer', 'kredx-labs', NULL, 'Applied AI / LLM Engineer (RAG & pgvector)', 'Data Science & Analytics', 'AI & DeepTech', 'Machine Learning',
   'hot_vacancy', 'full_time', 'hybrid', 12, 48, 1600000, 2500000, false, 2, ARRAY['Bengaluru', 'Pune'],
   ARRAY['Python', 'Generative AI', 'Machine Learning', 'PostgreSQL'], ARRAY['Docker', 'AWS', 'TypeScript'],
   'Productionize document intelligence, resume parsing, and semantic matching pipelines over pgvector.',
   '- Design evaluation harnesses for RAG & extraction models\n- Optimize vector HNSW recall & latency',
   ARRAY['AI Research Budget', 'Hybrid'], ARRAY[]::text[], 30, true, false, 6, 190, 2, 10),

  ('accenture-cloud-devops-walkin', 'accenture-global', NULL, 'Mega Walk-In Drive: Cloud & Kubernetes SRE', 'DevOps & Cloud Security', 'IT Services & Consulting', 'Cloud Infrastructure',
   'walk_in', 'full_time', 'hybrid', 24, 84, 1200000, 2200000, false, 12, ARRAY['Hyderabad', 'Pune', 'Gurugram'],
   ARRAY['Kubernetes', 'AWS', 'Docker', 'CI/CD'], ARRAY['Python', 'Google Cloud'],
   'Saturday Mega Walk-In Hiring Drive! Scan Drive QR at venue or pre-register online for on-the-spot technical rounds.',
   '- Manage production EKS/GKE multi-region clusters\n- Automate Terraform & GitHub Actions pipelines',
   ARRAY['Joining Bonus', 'Global Certifications'], ARRAY['Walk-In Drive'], 60, true, false, 31, 680, 4, 12),

  ('zoho-campus-flutter-intern', 'zoho-cloud', NULL, 'Summer Software Intern (Flutter & Web) — 2026 Batch', 'Engineering - Software & QA', 'Software Product & SaaS', 'Campus Internship',
   'internship', 'internship', 'wfo', 0, 12, 420000, 600000, false, 15, ARRAY['Chennai', 'Bengaluru'],
   ARRAY['Flutter', 'Dart', 'SQL'], ARRAY['React', 'Python'],
   '6-month hands-on product engineering internship with Pre-Placement Offer (PPO) pathway up to ₹14 LPA.',
   '- Build cross-platform UI features under Principal Engineer mentorship\n- Ship automated widget tests',
   ARRAY['PPO Opportunity', 'Stipend ₹35k-50k/mo', 'Free Meals'], ARRAY['Fresher Friendly', 'Naukri Campus'], 15, false, false, 44, 920, 6, 8),

  ('apex-confidential-vp-engineering', 'apex-talent-agency', 'Series-C FinTech Unicorn (Confidential)', 'Staff / Principal Mobile Architect (Confidential Client)', 'Engineering - Software & QA', 'FinTech & Banking', 'Engineering Leadership',
   'confidential', 'full_time', 'hybrid', 84, 156, 5500000, 8000000, false, 1, ARRAY['Bengaluru', 'Mumbai'],
   ARRAY['Flutter', 'System Design', 'Kotlin', 'Swift'], ARRAY['PostgreSQL', 'AWS'],
   'Verified Executive Mandate: Lead a 45-engineer consumer payments mobile org scaling to 50M monthly active users.',
   '- Own mobile platform reliability, modular SDK architecture & hiring bar',
   ARRAY['Executive ESOP Grant', 'Relocation Package'], ARRAY[]::text[], 60, true, true, 3, 145, 2, 20),

  ('razorpay-ui-ux-design-lead', 'razorpay-fin', NULL, 'Lead Product Designer (Design Systems)', 'UX, Design & Architecture', 'FinTech & Banking', 'Product Design',
   'standard', 'full_time', 'hybrid', 48, 96, 2600000, 4000000, false, 1, ARRAY['Bengaluru', 'Mumbai'],
   ARRAY['UI/UX Design', 'Product Management'], ARRAY['React', 'Flutter'],
   'Shape our unified multi-platform design language spanning responsive web dashboards and mobile apps.',
   '- Maintain accessible Figma token libraries\n- Partner with Flutter & React design-system engineers',
   ARRAY['Hybrid', 'Design Conference Budget'], ARRAY['Career Returners Welcome'], 60, false, false, 11, 210, 8, 36),

  ('accenture-data-analyst-ncr', 'accenture-global', NULL, 'Senior Data & BI Analyst (SQL + PowerBI)', 'Data Science & Analytics', 'IT Services & Consulting', 'Business Intelligence',
   'standard', 'full_time', 'hybrid', 24, 60, 1000000, 1650000, false, 6, ARRAY['Gurugram', 'Noida', 'New Delhi'],
   ARRAY['SQL', 'Data Analytics', 'Python'], ARRAY['PostgreSQL', 'Google Cloud'],
   'Deliver executive revenue and supply-chain insights across Fortune 500 enterprise accounts.',
   '- Build executive KPI models in SQL & BI suites\n- Automate weekly anomaly alerts',
   ARRAY['Cab Facility', 'Hybrid'], ARRAY[]::text[], 60, false, false, 22, 340, 12, 48),

  ('kredx-enterprise-saas-sales', 'kredx-labs', NULL, 'Enterprise Account Executive (B2B FinTech SaaS)', 'Sales & Business Development', 'FinTech & Banking', 'Enterprise Sales',
   'standard', 'full_time', 'wfo', 36, 84, 1800000, 3200000, false, 3, ARRAY['Mumbai', 'Gurugram', 'Bengaluru'],
   ARRAY['B2B SaaS Sales', 'Financial Modeling'], ARRAY['Product Management'],
   'Close ₹1Cr+ ACV supply-chain finance mandates with CFOs and Treasury heads across top enterprises.',
   '- Own full cycle outbound & enterprise demos\n- Uncapped quarterly accelerators',
   ARRAY['Uncapped Incentives', 'Travel Allowance'], ARRAY[]::text[], 30, true, false, 7, 155, 5, 30),

  ('zoho-react-typescript-ui', 'zoho-cloud', NULL, 'Senior Frontend Engineer (React + TypeScript)', 'Engineering - Software & QA', 'Software Product & SaaS', 'Frontend Development',
   'standard', 'full_time', 'hybrid', 24, 60, 1400000, 2200000, false, 4, ARRAY['Chennai', 'Pune', 'Remote'],
   ARRAY['React', 'TypeScript', 'Next.js'], ARRAY['GraphQL', 'CI/CD'],
   'Build blazing-fast, keyboard-first web productivity tools and collaborative spreadsheets.',
   '- Optimize bundle performance and WebWorker rendering\n- Maintain accessible component primitives',
   ARRAY['Hybrid', 'Free Meals'], ARRAY['PwD Friendly'], 60, false, false, 16, 290, 9, 40)
) AS v(slug, org_slug, client_org_name, title, dept, ind, role_cat, job_type, emp_type, work_mode, exp_min, exp_max, sal_min, sal_max, hide_sal, openings, cities, must_skills, good_skills, desc_md, resp_md, perks, div_tags, notice_max, buyout, blind, apps_cnt, views_cnt, act_hrs, pub_hrs)
JOIN public.organizations o ON o.slug = v.org_slug
ON CONFLICT (slug) DO NOTHING;

-- Seed Screening Questions for Active Jobs
INSERT INTO public.job_screening_questions (job_id, sort_order, question_text, question_type, options, is_knockout, expected_rule)
SELECT j.id, 1, 'Are you legally authorized to work in India without visa sponsorship?', 'yes_no', '["Yes", "No"]'::jsonb, true, '{"expected": "Yes"}'::jsonb
FROM public.jobs j WHERE j.slug = 'razorpay-senior-flutter-architect'
ON CONFLICT DO NOTHING;

INSERT INTO public.job_screening_questions (job_id, sort_order, question_text, question_type, options, is_knockout, expected_rule)
SELECT j.id, 2, 'Can you join within 60 days (including notice buyout)?', 'yes_no', '["Yes", "No"]'::jsonb, false, '{}'::jsonb
FROM public.jobs j WHERE j.slug = 'razorpay-senior-flutter-architect'
ON CONFLICT DO NOTHING;

-- Seed QR Walk-In Drive for the Walk-In Job
INSERT INTO public.qr_walkin_drives (job_id, organization_id, title, drive_code, venue, drive_date, start_time, end_time)
SELECT j.id, j.organization_id, 'Accenture Saturday Cloud & K8s Mega Drive', 'ACC-K8S-2026', 'Accenture Tech Park, Tower B, HiTech City, Hyderabad', CURRENT_DATE + 7, '09:30 AM', '04:30 PM'
FROM public.jobs j WHERE j.slug = 'accenture-cloud-devops-walkin'
ON CONFLICT (drive_code) DO NOTHING;

-- Seed AmbitionBox-Style Company Reviews, Salaries & Interview Experiences
INSERT INTO public.company_reviews (organization_id, role_title, employment_status, overall_rating, wlb_rating, salary_rating, security_rating, growth_rating, culture_rating, pros, cons, official_reply, moderation_status)
SELECT id, 'Senior Software Engineer', 'current', 4.5, 4.2, 4.6, 4.3, 4.5, 4.6,
  'High engineering ownership, strong Flutter/backend architecture standards, great ESOP upside and flexible hybrid setup.',
  'Fast-paced sprint deadlines during major product launches require solid planning.',
  'Thank you for sharing your journey! We continue investing heavily in engineering autonomy and wellness.',
  'approved'
FROM public.organizations WHERE slug = 'razorpay-fin'
ON CONFLICT DO NOTHING;

INSERT INTO public.company_reviews (organization_id, role_title, employment_status, overall_rating, wlb_rating, salary_rating, security_rating, growth_rating, culture_rating, pros, cons, moderation_status)
SELECT id, 'Product Engineer', 'current', 4.3, 4.4, 4.3, 4.5, 4.2, 4.4,
  'Transparent leadership, quick feedback cycles, and competitive payouts.',
  'Cross-team dependencies can take coordination during quarterly OKR resets.',
  'approved'
FROM public.organizations WHERE slug = 'razorpay-fin'
ON CONFLICT DO NOTHING;

INSERT INTO public.company_reviews (organization_id, role_title, employment_status, overall_rating, wlb_rating, salary_rating, security_rating, growth_rating, culture_rating, pros, cons, moderation_status)
SELECT id, 'Member Technical Staff', 'current', 4.5, 4.7, 4.1, 4.9, 4.4, 4.6,
  'Unmatched job security, deep systems engineering culture, zero layoffs history, and awesome campus food.',
  'Pay is tilted more towards long-term stability than aggressive early startup cash.',
  'approved'
FROM public.organizations WHERE slug = 'zoho-cloud'
ON CONFLICT DO NOTHING;

INSERT INTO public.company_salaries (organization_id, role_title, city, experience_years, fixed_ctc, variable_ctc, total_ctc)
SELECT id, 'Senior Flutter Engineer', 'Bengaluru', 4.5, 2800000, 400000, 3200000 FROM public.organizations WHERE slug = 'razorpay-fin';
INSERT INTO public.company_salaries (organization_id, role_title, city, experience_years, fixed_ctc, variable_ctc, total_ctc)
SELECT id, 'Senior Product Manager', 'Bengaluru', 6.0, 3400000, 600000, 4000000 FROM public.organizations WHERE slug = 'razorpay-fin';
INSERT INTO public.company_salaries (organization_id, role_title, city, experience_years, fixed_ctc, variable_ctc, total_ctc)
SELECT id, 'Member Technical Staff', 'Chennai', 3.5, 1900000, 200000, 2100000 FROM public.organizations WHERE slug = 'zoho-cloud';

INSERT INTO public.interview_experiences (organization_id, role_title, difficulty, outcome, rounds_count, process_summary, questions_asked, tips)
SELECT id, 'Senior Flutter Architect', 'medium', 'selected', 4,
  'Round 1: Live Flutter responsive UI + state machine coding. Round 2: Supabase RLS & PostgreSQL indexing deep dive. Round 3: System Design (real-time chat + offline sync). Round 4: Hiring Manager & Culture.',
  ARRAY['How do you design an adaptive 3-tier Flutter layout without duplicating business logic?', 'Explain Postgres keyset cursor pagination vs OFFSET on 10M rows', 'Design offline-first ATS sync with conflict resolution'],
  'Keep Riverpod state clean and explicitly walk through edge cases like token refresh and RLS performance.'
FROM public.organizations WHERE slug = 'razorpay-fin';

-- Starter Credits for Seeded Verified Orgs
INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, note)
SELECT id, 'resdex_unlock', 100, 100, 'seed_grant', 'Seeded Enterprise Resdex Pool' FROM public.organizations WHERE kyc_status = 'verified';
INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, note)
SELECT id, 'nvite', 200, 200, 'seed_grant', 'Seeded NVite Pool' FROM public.organizations WHERE kyc_status = 'verified';
INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, note)
SELECT id, 'job_post', 25, 25, 'seed_grant', 'Seeded Job Post Pool' FROM public.organizations WHERE kyc_status = 'verified';
INSERT INTO public.credit_ledger (organization_id, credit_type, delta, balance_after, reference_type, note)
SELECT id, 'hot_vacancy', 10, 10, 'seed_grant', 'Seeded Hot Vacancy Pool' FROM public.organizations WHERE kyc_status = 'verified';
