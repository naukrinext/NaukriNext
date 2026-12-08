import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../shared/models/user_models.dart';
import '../../shared/models/job_models.dart';
import '../cache/local_cache.dart';
import '../services/fcm_token_service.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

class AuthSessionState {
  const AuthSessionState({
    this.isLoading = true,
    this.profile,
    this.activeOrg,
    this.orgRole,
    this.featureFlags = const {},
  });

  final bool isLoading;
  final AppProfile? profile;
  final OrganizationSummary? activeOrg;
  final String? orgRole;
  final Map<String, dynamic> featureFlags;

  bool get isSignedIn => profile != null;
  String get activeRole => profile?.activeRole ?? 'guest';

  AuthSessionState copyWith({
    bool? isLoading,
    AppProfile? profile,
    bool clearProfile = false,
    OrganizationSummary? activeOrg,
    bool clearOrg = false,
    String? orgRole,
    Map<String, dynamic>? featureFlags,
  }) {
    return AuthSessionState(
      isLoading: isLoading ?? this.isLoading,
      profile: clearProfile ? null : (profile ?? this.profile),
      activeOrg: clearOrg ? null : (activeOrg ?? this.activeOrg),
      orgRole: clearOrg ? null : (orgRole ?? this.orgRole),
      featureFlags: featureFlags ?? this.featureFlags,
    );
  }
}

class AuthController extends Notifier<AuthSessionState> {
  StreamSubscription<AuthState>? _sub;
  Future<void>? _inflightReload;

  @override
  AuthSessionState build() {
    final client = ref.read(supabaseClientProvider);
    _sub?.cancel();
    _sub = client.auth.onAuthStateChange.listen((authState) {
      final ev = authState.event;
      if (ev == AuthChangeEvent.tokenRefreshed &&
          client.auth.currentUser?.id == state.profile?.id) {
        return;
      }
      reloadSession(
        force:
            ev == AuthChangeEvent.signedIn ||
            ev == AuthChangeEvent.signedOut ||
            ev == AuthChangeEvent.userUpdated,
      );
    });
    ref.onDispose(() => _sub?.cancel());

    final user = client.auth.currentUser;
    if (user == null) {
      Future.microtask(() => reloadSession());
      return const AuthSessionState(isLoading: false);
    }

    final cachedBoot = LocalAppCache.getBootMap(user.id);
    if (cachedBoot != null) {
      Future.microtask(() => reloadSession());
      return _parseBootstrapState(user, cachedBoot);
    }

    Future.microtask(() {
      if (_inflightReload == null && state.isLoading) {
        reloadSession();
      }
    });
    return const AuthSessionState(isLoading: true);
  }

  AuthSessionState _parseBootstrapState(User user, Map<String, dynamic> boot) {
    final flags = Map<String, dynamic>.from(
      boot['feature_flags'] as Map? ?? const {},
    );
    final profMap = boot['profile'] is Map
        ? Map<String, dynamic>.from(boot['profile'] as Map)
        : null;
    final roles = List<String>.from(
      (boot['roles'] as List? ?? const []).map((e) => e.toString()),
    );
    if (roles.isEmpty) roles.add('seeker');

    final fallbackIntent =
        (user.userMetadata?['requested_role'] ??
                user.userMetadata?['role_intent'])
            ?.toString();
    final safeFallbackRole = fallbackIntent == 'recruiter'
        ? 'recruiter'
        : 'seeker';

    final profile = profMap != null
        ? AppProfile.fromMap(profMap, roles: roles)
        : AppProfile(
            id: user.id,
            fullName: user.userMetadata?['full_name']?.toString() ?? 'User',
            email: user.email ?? '',
            activeRole: safeFallbackRole,
            roles: roles,
          );

    final orgMap = boot['active_org'] is Map
        ? Map<String, dynamic>.from(boot['active_org'] as Map)
        : null;
    final org = orgMap != null ? OrganizationSummary.fromMap(orgMap) : null;
    final orgRole = boot['org_role']?.toString();

    return AuthSessionState(
      isLoading: false,
      profile: profile,
      activeOrg: org,
      orgRole: orgRole,
      featureFlags: flags,
    );
  }

  Future<void> reloadSession({bool force = false}) {
    if (!force && _inflightReload != null) {
      return _inflightReload!;
    }
    final fut = _performReloadSession();
    _inflightReload = fut;
    fut.whenComplete(() {
      if (identical(_inflightReload, fut)) {
        _inflightReload = null;
      }
    });
    return fut;
  }

  Future<void> _performReloadSession() async {
    final client = ref.read(supabaseClientProvider);
    final user = client.auth.currentUser;
    if (user == null) {
      state = const AuthSessionState(isLoading: false);
      return;
    }

    if (state.profile == null && LocalAppCache.getBootMap(user.id) == null) {
      final requestedRole =
          (user.userMetadata?['requested_role'] ??
                  user.userMetadata?['role_intent'])
              ?.toString();
      final provisionalRole = requestedRole == 'recruiter'
          ? 'recruiter'
          : 'seeker';
      state = AuthSessionState(
        isLoading: false,
        profile: AppProfile(
          id: user.id,
          fullName: user.userMetadata?['full_name']?.toString() ?? 'User',
          email: user.email ?? '',
          activeRole: provisionalRole,
          roles: [provisionalRole],
        ),
        featureFlags: state.featureFlags,
      );
    }

    try {
      final raw = await client.rpc('get_my_session_bootstrap');
      final boot = Map<String, dynamic>.from(raw as Map);

      final bootProf = boot['profile'];
      final status =
          (bootProf is Map ? bootProf['account_status']?.toString() : null) ??
          'active';
      if (status != 'active') {
        await LocalAppCache.clearUser(user.id);
        state = _parseBootstrapState(user, boot);
        return;
      }

      LocalAppCache.saveBootMap(user.id, boot);
      state = _parseBootstrapState(user, boot);
      unawaited(FcmTokenService.syncCurrentUserToken(client));
    } catch (_) {
      if (state.profile == null) {
        final intent =
            (user.userMetadata?['requested_role'] ??
                    user.userMetadata?['role_intent'])
                ?.toString();
        final safeRole = intent == 'recruiter' ? 'recruiter' : 'seeker';
        state = AuthSessionState(
          isLoading: false,
          profile: AppProfile(
            id: user.id,
            fullName: user.userMetadata?['full_name']?.toString() ?? 'User',
            email: user.email ?? '',
            activeRole: safeRole,
            roles: [safeRole],
          ),
          featureFlags: state.featureFlags,
        );
      } else {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> signOut() async {
    final client = ref.read(supabaseClientProvider);
    final prevUid = state.profile?.id ?? client.auth.currentUser?.id;
    try {
      await FcmTokenService(client).unregisterToken();
    } catch (_) {}
    state = AuthSessionState(
      isLoading: false,
      featureFlags: state.featureFlags,
    );
    await LocalAppCache.clearUser(prevUid);
    await client.auth.signOut();
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthSessionState>(AuthController.new);

class TaxonomyBundle {
  const TaxonomyBundle({
    this.skills = const [],
    this.cities = const [],
    this.industries = const [],
    this.departments = const [],
    this.institutes = const [],
  });

  final List<String> skills;
  final List<String> cities;
  final List<String> industries;
  final List<String> departments;
  final List<String> institutes;
  static TaxonomyBundle parseMap(Map<String, dynamic> map) {
    return TaxonomyBundle(
      skills: List<String>.from(
        (map['skills'] as List? ?? const []).map((e) => e.toString()),
      ),
      cities: List<String>.from(
        (map['cities'] as List? ?? const []).map((e) => e.toString()),
      ),
      industries: List<String>.from(
        (map['industries'] as List? ?? const []).map((e) => e.toString()),
      ),
      departments: List<String>.from(
        (map['departments'] as List? ?? const []).map((e) => e.toString()),
      ),
      institutes: List<String>.from(
        (map['institutes'] as List? ?? const []).map((e) => e.toString()),
      ),
    );
  }
}

final taxonomyProvider = FutureProvider<TaxonomyBundle>((ref) async {
  final cached = LocalAppCache.getTaxonomy();
  if (cached != null) {
    return TaxonomyBundle.parseMap(cached);
  }
  final client = ref.read(supabaseClientProvider);
  final raw = await client.rpc('get_taxonomy_bundle');
  final map = Map<String, dynamic>.from(raw as Map);
  LocalAppCache.saveTaxonomy(map);
  return TaxonomyBundle.parseMap(map);
});

/// Resolves which portal's notifications should be shown for [profile].
String resolveNotificationPortalRole(AppProfile? profile) {
  if (profile == null) return 'guest';
  if (profile.isAdmin || profile.activeRole == 'admin') return 'admin';
  if (profile.activeRole == 'recruiter' || profile.isRecruiter)
    return 'recruiter';
  return 'seeker';
}

/// Filters raw notification rows so cross-role alerts (such as candidate
/// `profile_viewed` alerts or seeker-only routes) never surface on the
/// wrong portal bell.
List<NotificationItem> filterNotificationsForPortalRole(
  List<NotificationItem> items, {
  required String portalRole,
}) {
  const seekerOnlyTypes = {
    'profile_viewed',
    'followed_job_alert',
    'application_status',
    'stage_changed',
    'nvite',
    'offer_released',
  };
  const recruiterOnlyTypes = {'new_application', 'interview_confirmed'};

  return items.where((n) {
    final route = (n.actionRoute ?? '').trim();
    if (portalRole == 'recruiter') {
      if (seekerOnlyTypes.contains(n.type)) return false;
      if (route.startsWith('/seeker') || route.startsWith('/admin'))
        return false;
      return true;
    }
    if (portalRole == 'admin') {
      if (seekerOnlyTypes.contains(n.type) ||
          recruiterOnlyTypes.contains(n.type))
        return false;
      if (route.startsWith('/seeker') || route.startsWith('/recruiter'))
        return false;
      return true;
    }
    if (portalRole == 'seeker') {
      if (recruiterOnlyTypes.contains(n.type)) return false;
      if (route.startsWith('/recruiter') || route.startsWith('/admin'))
        return false;
      return true;
    }
    return false;
  }).toList();
}

final unreadNotificationsProvider = StreamProvider<List<NotificationItem>>((
  ref,
) {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  final portalRole = ref.watch(
    authControllerProvider.select(
      (a) => resolveNotificationPortalRole(a.profile),
    ),
  );
  if (uid == null || uid.isEmpty || portalRole == 'guest') {
    return Stream.value(const []);
  }
  final client = ref.read(supabaseClientProvider);
  return client
      .from('notifications')
      .stream(primaryKey: ['id'])
      .eq('user_id', uid)
      .order('created_at', ascending: false)
      .limit(30)
      .map(
        (rows) => filterNotificationsForPortalRole(
          rows.map(NotificationItem.fromMap).toList(),
          portalRole: portalRole,
        ),
      );
});

final platformAnnouncementProvider = FutureProvider<Map<String, dynamic>>((
  ref,
) async {
  final client = ref.read(supabaseClientProvider);
  final row = await client
      .from('system_settings')
      .select('value')
      .eq('key', 'platform_announcement')
      .maybeSingle();
  final val = row?['value'];
  if (val is Map) {
    return Map<String, dynamic>.from(val);
  }
  return const {'enabled': false, 'title': '', 'message': ''};
});

final platformMaintenanceProvider = FutureProvider<Map<String, dynamic>>((
  ref,
) async {
  final client = ref.read(supabaseClientProvider);
  final row = await client
      .from('system_settings')
      .select('value')
      .eq('key', 'maintenance_mode')
      .maybeSingle();
  final val = row?['value'];
  if (val is Map) {
    return Map<String, dynamic>.from(val);
  }
  return const {'read_only_mode': false};
});
