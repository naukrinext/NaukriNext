import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_widgets.dart';

class AuthPortalPage extends ConsumerStatefulWidget {
  const AuthPortalPage({super.key, this.initialMode = 'login'});

  final String initialMode;

  @override
  ConsumerState<AuthPortalPage> createState() => _AuthPortalPageState();
}

class _AuthPortalPageState extends ConsumerState<AuthPortalPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  late bool _isRegister;
  String _roleIntent = 'seeker'; // 'seeker' | 'recruiter'
  bool _awaitingOtp = false;
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _isRegister = widget.initialMode == 'register';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _loading = true);
    final client = ref.read(supabaseClientProvider);
    final email = _emailCtrl.text.trim();
    final pwd = _passwordCtrl.text;

    try {
      if (_isRegister) {
        final res = await client.auth.signUp(
          email: email,
          password: pwd,
          data: {
            'full_name': _nameCtrl.text.trim(),
            'requested_role': _roleIntent,
          },
        );
        if (res.session == null) {
          if (mounted) {
            setState(() {
              _awaitingOtp = true;
              _loading = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Verification code sent to your email. Enter the code to activate your account.')),
            );
          }
          return;
        }
        await ref.read(authControllerProvider.notifier).reloadSession();
        if (mounted) {
          context.go(_roleIntent == 'recruiter' ? '/auth/recruiter-onboarding' : '/auth/seeker-onboarding');
        }
      } else {
        await client.auth.signInWithPassword(email: email, password: pwd);
        await ref.read(authControllerProvider.notifier).reloadSession();
        if (mounted) {
          final auth = ref.read(authControllerProvider);
          final prof = auth.profile;
          if (prof != null && (prof.isAdmin || auth.activeRole == 'admin')) {
            context.go('/admin');
          } else if (prof != null && (auth.activeRole == 'recruiter' || prof.isRecruiter)) {
            context.go(auth.activeOrg != null ? '/recruiter' : '/auth/recruiter-onboarding');
          } else {
            context.go('/seeker/profile');
          }
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        if (e.message.toLowerCase().contains('not confirmed')) {
          setState(() => _awaitingOtp = true);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: NaukriColors.rose),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Authentication failed: $e'), backgroundColor: NaukriColors.rose),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyEmailOtp() async {
    if (_otpCtrl.text.trim().length < 6) return;
    setState(() => _loading = true);
    try {
      await ref.read(supabaseClientProvider).auth.verifyOTP(
            type: OtpType.signup,
            email: _emailCtrl.text.trim(),
            token: _otpCtrl.text.trim(),
          );
      await ref.read(authControllerProvider.notifier).reloadSession();
      if (mounted) {
        context.go(_roleIntent == 'recruiter' ? '/auth/recruiter-onboarding' : '/auth/seeker-onboarding');
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: NaukriColors.rose),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signInAfterLinkConfirm() async {
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      await client.auth.signInWithPassword(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
      await ref.read(authControllerProvider.notifier).reloadSession();
      if (mounted) {
        context.go(_roleIntent == 'recruiter' ? '/auth/recruiter-onboarding' : '/auth/seeker-onboarding');
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: NaukriColors.rose),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendConfirmation() async {
    setState(() => _loading = true);
    try {
      await ref.read(supabaseClientProvider).auth.resend(
            type: OtpType.signup,
            email: _emailCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Confirmation link / code re-sent! Check Inbox & Spam.')),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: NaukriColors.rose),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = Breakpoints.of(context) != ScreenTier.mobile;

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: () => context.go('/seeker'),
          child: const NaukriBrandLogo(compact: true),
        ),
        actions: [
          TextButton(
            onPressed: () => context.go('/seeker'),
            child: Text(
              (MediaQuery.sizeOf(context).width < 460 || MediaQuery.textScalerOf(context).scale(1) > 1.3)
                  ? 'Guest Jobs'
                  : 'Browse Jobs as Guest',
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1020),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(flex: 5, child: _NaukriValuePanel()),
                      const SizedBox(width: 28),
                      Expanded(flex: 6, child: _buildAuthCard()),
                    ],
                  )
                : _buildAuthCard(),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthCard() {
    if (_awaitingOtp) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.mailCheck, size: 36, color: NaukriColors.primaryBlue),
              const SizedBox(height: 12),
              Text('Verify your email', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'Check ${_emailCtrl.text.trim()} (Inbox & Spam). Click the confirmation link inside the email, OR enter a 6-digit OTP code if provided:',
                style: const TextStyle(color: NaukriColors.slateText),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _signInAfterLinkConfirm,
                  style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                  icon: const Icon(LucideIcons.circleCheck, size: 16),
                  label: Text(_loading ? 'Checking...' : 'I Clicked Confirmation Link · Continue'),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Or 6-Digit OTP Code (Optional)', prefixIcon: Icon(LucideIcons.lock)),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _loading ? null : _verifyEmailOtp,
                  child: const Text('Verify OTP Code'),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _loading ? null : _resendConfirmation,
                    child: const Text('Resend Confirmation Email'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _awaitingOtp = false),
                    child: const Text('Back to Sign In / Register'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: AnimatedSize(
          duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
          curve: NaukriMotion.curve,
          alignment: Alignment.topCenter,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    style: SegmentedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Login', maxLines: 1, softWrap: false),
                        ),
                        icon: Icon(LucideIcons.logIn, size: 16),
                      ),
                      ButtonSegment(
                        value: true,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Register', maxLines: 1, softWrap: false),
                        ),
                        icon: Icon(LucideIcons.userPlus, size: 16),
                      ),
                    ],
                    selected: {_isRegister},
                    onSelectionChanged: (s) => setState(() => _isRegister = s.first),
                  ),
                ),
                const SizedBox(height: 20),
                AnimatedSwitcher(
                  duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                  child: Column(
                    key: ValueKey(_isRegister),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isRegister ? 'Create your Naukri Next profile' : 'Welcome back to Naukri Next',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isRegister
                            ? 'Select your strict account type below (Seeker & Recruiter accounts stay separate).'
                            : 'Sign in with your Job Seeker or Recruiter account.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              if (_isRegister) ...[
                Row(
                  children: [
                    Expanded(
                      child: _RolePickTile(
                        title: 'Job Seeker / Campus',
                        subtitle: 'Find verified jobs & track status',
                        icon: LucideIcons.user,
                        selected: _roleIntent == 'seeker',
                        onTap: () => setState(() => _roleIntent = 'seeker'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RolePickTile(
                        title: 'Employer / Recruiter',
                        subtitle: 'Post jobs, Resdex & ATS',
                        icon: LucideIcons.briefcaseBusiness,
                        selected: _roleIntent == 'recruiter',
                        onTap: () => setState(() => _roleIntent = 'recruiter'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    hintText: 'What is your name?',
                    prefixIcon: Icon(LucideIcons.user, size: 18),
                  ),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your full name' : null,
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email ID',
                  hintText: 'name@company.com',
                  prefixIcon: Icon(LucideIcons.mail, size: 18),
                ),
                validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscure,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  hintText: 'Minimum 6 characters',
                  prefixIcon: const Icon(LucideIcons.lock, size: 18),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: AnimatedSwitcher(
                      duration: NaukriMotion.durationOf(context, NaukriMotion.quick),
                      child: Icon(
                        _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        key: ValueKey(_obscure),
                        size: 18,
                      ),
                    ),
                  ),
                ),
                validator: (v) => (v == null || v.length < 6) ? 'Minimum 6 characters required' : null,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _loading ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _isRegister ? NaukriColors.coralAccent : NaukriColors.primaryBlue,
                  ),
                  child: _loading
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                            SizedBox(width: 10),
                            Text('Please wait...'),
                          ],
                        )
                      : Text(
                          _isRegister
                              ? (_roleIntent == 'recruiter' ? 'Continue to Employer Setup' : 'Register & Start Onboarding')
                              : 'Login to Naukri Next',
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }
}

class _RolePickTile extends StatelessWidget {
  const _RolePickTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fast = NaukriMotion.durationOf(context, NaukriMotion.fast);
    return NaukriPressableScale(
      onTap: onTap,
      pressedScale: 0.97,
      child: AnimatedContainer(
        duration: fast,
        curve: NaukriMotion.curve,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? NaukriColors.primaryBlueTint : NaukriColors.canvas,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? NaukriColors.primaryBlue : NaukriColors.hairline,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: NaukriColors.primaryBlue.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 22, color: selected ? NaukriColors.primaryBlue : NaukriColors.slateText),
                const Spacer(),
                AnimatedSwitcher(
                  duration: fast,
                  child: selected
                      ? const Icon(LucideIcons.circleCheck, key: ValueKey(true), size: 17, color: NaukriColors.primaryBlue)
                      : const SizedBox(key: ValueKey(false), width: 17, height: 17),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
          ],
        ),
      ),
    );
  }
}

class _NaukriValuePanel extends StatelessWidget {
  const _NaukriValuePanel();

  @override
  Widget build(BuildContext context) {
    final bullets = [
      (LucideIcons.shieldCheck, 'Zero-Fee & KYC Verified Employers', 'Every employer passes domain & GST/CIN checks before publishing live.'),
      (LucideIcons.activity, 'Anti-Ghost Hiring Pulse', 'See real recruiter response times & active review status before applying.'),
      (LucideIcons.sparkles, 'AI ATS Resume Diff & Skill Badges', 'Compare your resume against any JD and earn proctored skill badges.'),
      (LucideIcons.radar, 'Resdex Boolean + RMS ATS', 'Complete recruiter sourcing, 3-slot scheduling, scorecards, and QR drives.'),
    ];

    return Card(
      color: NaukriColors.primaryBlueTint.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const NaukriBrandLogo(portalLabel: 'CAREER & HIRING OS'),
            const SizedBox(height: 20),
            Text(
              'Find your next career breakthrough — faster & transparent.',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            ...bullets.map((b) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.white,
                        child: Icon(b.$1, size: 18, color: NaukriColors.primaryBlue),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: NaukriColors.navyInk)),
                            const SizedBox(height: 2),
                            Text(b.$3, style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
