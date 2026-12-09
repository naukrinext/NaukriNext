import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/config/app_contact_config.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_widgets.dart';

class AuthPortalPage extends ConsumerStatefulWidget {
  const AuthPortalPage({
    super.key,
    this.initialMode = 'login',
    this.blockedNotice,
  });

  final String initialMode;
  final String? blockedNotice;

  @override
  ConsumerState<AuthPortalPage> createState() => _AuthPortalPageState();
}

class _AuthPortalPageState extends ConsumerState<AuthPortalPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  late bool _isRegister;
  String _roleIntent = 'seeker'; // 'seeker' | 'recruiter'
  bool _awaitingEmailConfirm = false;
  bool _loading = false;
  bool _obscure = true;

  bool get _supportsGoogleSignIn =>
      kIsWeb || defaultTargetPlatform != TargetPlatform.android;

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
        if (SecurityValidators.isDisposableEmail(email)) {
          setState(() => _loading = false);
          showAppSnackBar(
            'Temporary or disposable email domains are blocked. Use a permanent email address.',
            isError: true,
          );
          return;
        }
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
              _awaitingEmailConfirm = true;
              _loading = false;
            });
            showAppSnackBar(
              'Confirmation link sent to your email. Click the link, then tap Continue.',
            );
          }
          return;
        }
        await ref.read(authControllerProvider.notifier).reloadSession();
        if (mounted) {
          context.go(
            _roleIntent == 'recruiter'
                ? '/auth/recruiter-onboarding'
                : '/auth/seeker-onboarding',
          );
        }
      } else {
        await client.auth.signInWithPassword(email: email, password: pwd);
        await ref.read(authControllerProvider.notifier).reloadSession();
        if (mounted) {
          final auth = ref.read(authControllerProvider);
          final prof = auth.profile;
          if (prof != null && (prof.isAdmin || auth.activeRole == 'admin')) {
            context.go('/admin');
          } else if (prof != null &&
              (auth.activeRole == 'recruiter' || prof.isRecruiter)) {
            context.go(
              auth.activeOrg != null
                  ? '/recruiter'
                  : '/auth/recruiter-onboarding',
            );
          } else {
            context.go('/seeker');
          }
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        if (e.message.toLowerCase().contains('not confirmed')) {
          setState(() => _awaitingEmailConfirm = true);
        }
        showAppSnackBar(
          SecurityValidators.friendlyAuthError(e.message),
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(SecurityValidators.friendlyAuthError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (!_supportsGoogleSignIn) return;
    if (_loading) return;
    if (_isRegister && _roleIntent == 'recruiter') {
      showAppSnackBar(
        'Employer registration requires an official company email & password above (personal Gmail accounts are blocked for Employer workspaces).',
        isError: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final launched = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? Uri.base.resolve('/login-callback').toString()
            : 'com.rct.naukrinext://login-callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        showAppSnackBar(
          'Could not open Google sign-in. Please verify Google Auth is enabled in Supabase.',
          isError: true,
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        showAppSnackBar(
          SecurityValidators.friendlyAuthError(e.message),
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(SecurityValidators.friendlyAuthError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openLegalPage(String path) async {
    final uri = Uri.https('naukrinext.in', path);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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
        context.go(
          _roleIntent == 'recruiter'
              ? '/auth/recruiter-onboarding'
              : '/auth/seeker-onboarding',
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        showAppSnackBar(
          SecurityValidators.friendlyAuthError(e.message),
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(SecurityValidators.friendlyAuthError(e), isError: true);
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
              (MediaQuery.sizeOf(context).width < 460 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3)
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
                : Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              NaukriColors.heroNavyDark,
                              NaukriColors.heroBlueMid,
                              NaukriColors.primaryBlue,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const NaukriBrandLogo(
                              portalLabel: 'Dream • Apply • Grow',
                              compact: true,
                              onDark: true,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Your Next Career Move Starts Here!',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Verified Employers · Instant Apply · Anti-Ghost Hiring Pulse',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildAuthCard(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthCard() {
    if (_awaitingEmailConfirm) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.mailCheck,
                size: 36,
                color: NaukriColors.primaryBlue,
              ),
              const SizedBox(height: 12),
              Text(
                'Confirm your email',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Check ${_emailCtrl.text.trim()} (Inbox & Spam) and click the confirmation link inside the email. Once confirmed, click below to continue:',
                style: const TextStyle(color: NaukriColors.slateText),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _signInAfterLinkConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: NaukriColors.emerald,
                  ),
                  icon: const Icon(LucideIcons.circleCheck, size: 16),
                  label: Text(
                    _loading
                        ? 'Checking...'
                        : 'I Clicked Confirmation Link · Continue',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _awaitingEmailConfirm = false),
                child: const Text('Back to Sign In / Register'),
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
                if (widget.blockedNotice == 'suspended') ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: NaukriColors.roseTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: NaukriColors.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Account Suspended / Restricted',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: NaukriColors.rose,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Access to portal actions has been locked by Trust & Governance Ops.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: NaukriColors.navyInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .signOut(),
                          child: const Text('Sign Out Session'),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    style: SegmentedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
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
                    onSelectionChanged: (s) =>
                        setState(() => _isRegister = s.first),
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
                        _isRegister
                            ? 'Create your Naukri Next profile'
                            : 'Welcome back to Naukri Next',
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
                          onTap: () =>
                              setState(() => _roleIntent = 'recruiter'),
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
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter your full name'
                        : null,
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
                  validator: (v) => SecurityValidators.isValidEmailFormat(v)
                      ? null
                      : 'Enter a valid email address',
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscure,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    hintText: _isRegister
                        ? 'Min 8 chars (A-Z, a-z, 0-9)'
                        : 'Enter password',
                    prefixIcon: const Icon(LucideIcons.lock, size: 18),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: AnimatedSwitcher(
                        duration: NaukriMotion.durationOf(
                          context,
                          NaukriMotion.quick,
                        ),
                        child: Icon(
                          _obscure
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          key: ValueKey(_obscure),
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  validator: (v) {
                    if (_isRegister) {
                      return SecurityValidators.validateRegistrationPassword(v);
                    }
                    return (v == null || v.length < 6)
                        ? 'Minimum 6 characters required'
                        : null;
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _loading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _isRegister
                          ? NaukriColors.coralAccent
                          : NaukriColors.primaryBlue,
                    ),
                    child: _loading
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text('Please wait...'),
                            ],
                          )
                        : Text(
                            _isRegister
                                ? (_roleIntent == 'recruiter'
                                      ? 'Continue to Employer Setup'
                                      : 'Register & Start Onboarding')
                                : 'Login to Naukri Next',
                          ),
                  ),
                ),
                if (_supportsGoogleSignIn) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'or',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: NaukriColors.slateText),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: _loading ? null : _signInWithGoogle,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: NaukriColors.navyInk,
                        side: const BorderSide(color: NaukriColors.hairline),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _GoogleLogoIcon(size: 18),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _isRegister
                                  ? (_roleIntent == 'recruiter'
                                        ? 'Company Email Required for Employers'
                                        : 'Continue with Google (Job Seeker)')
                                  : 'Sign in with Google',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Support & Privacy (${AppContactConfig.developerName}): ${AppContactConfig.supportEmail} · ${AppContactConfig.supportPhone}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: NaukriColors.mutedText,
                    fontSize: 11.5,
                  ),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => _openLegalPage('/privacy-policy.html'),
                      child: const Text('Privacy Policy'),
                    ),
                    TextButton(
                      onPressed: () => _openLegalPage('/delete-account.html'),
                      child: const Text('Delete Account'),
                    ),
                    TextButton(
                      onPressed: () => _openLegalPage('/terms-of-service.html'),
                      child: const Text('Terms of Service'),
                    ),
                  ],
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
              ? [
                  BoxShadow(
                    color: NaukriColors.primaryBlue.withValues(alpha: 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected
                      ? NaukriColors.primaryBlue
                      : NaukriColors.slateText,
                ),
                const Spacer(),
                AnimatedSwitcher(
                  duration: fast,
                  child: selected
                      ? const Icon(
                          LucideIcons.circleCheck,
                          key: ValueKey(true),
                          size: 17,
                          color: NaukriColors.primaryBlue,
                        )
                      : const SizedBox(
                          key: ValueKey(false),
                          width: 17,
                          height: 17,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: NaukriColors.navyInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11.5,
                color: NaukriColors.mutedText,
              ),
            ),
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
      (
        LucideIcons.shieldCheck,
        'Zero-Fee & KYC Verified Employers',
        'Every employer passes domain & GST/CIN checks before publishing live.',
      ),
      (
        LucideIcons.activity,
        'Anti-Ghost Hiring Pulse',
        'See real recruiter response times & active review status before applying.',
      ),
      (
        LucideIcons.sparkles,
        'AI ATS Resume Diff & Skill Badges',
        'Compare your resume against any JD and earn proctored skill badges.',
      ),
      (
        LucideIcons.radar,
        'Resdex Boolean + RMS ATS',
        'Complete recruiter sourcing, 3-slot scheduling, scorecards, and QR drives.',
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            NaukriColors.heroNavyDark,
            NaukriColors.heroBlueMid,
            NaukriColors.primaryBlue,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const NaukriBrandLogo(
              portalLabel: 'Dream • Apply • Grow',
              onDark: true,
            ),
            const SizedBox(height: 20),
            Text(
              'Your Next Career Move Starts Here!',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Find Genuine Jobs, Walk-in Interviews & Verified Employers',
              style: TextStyle(
                fontSize: 13.5,
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
            const SizedBox(height: 22),
            ...bullets.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      child: Icon(b.$1, size: 18, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.$2,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            b.$3,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Crisp vector-rendered 4-color Google "G" mark (offline-safe & resolution-independent).
class _GoogleLogoIcon extends StatelessWidget {
  const _GoogleLogoIcon({this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final center = Offset(12 * s, 12 * s);
    final arcRect = Rect.fromCircle(center: center, radius: 9.0 * s);
    final strokeW = 4.0 * s;

    Paint arcPaint(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: 11.0 * s)),
    );

    // Top Red arc
    canvas.drawArc(
      arcRect,
      -2.42,
      1.77,
      false,
      arcPaint(const Color(0xFFEA4335)),
    );
    // Left Yellow arc
    canvas.drawArc(
      arcRect,
      2.45,
      1.45,
      false,
      arcPaint(const Color(0xFFFBBC05)),
    );
    // Bottom Green arc
    canvas.drawArc(
      arcRect,
      0.55,
      1.94,
      false,
      arcPaint(const Color(0xFF34A853)),
    );
    // Right Blue arc + horizontal crossbar of the "G"
    canvas.drawArc(
      arcRect,
      -0.22,
      0.81,
      false,
      arcPaint(const Color(0xFF4285F4)),
    );
    canvas.drawRect(
      Rect.fromLTRB(12.0 * s, 10.0 * s, 23.5 * s, 14.0 * s),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..style = PaintingStyle.fill,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
