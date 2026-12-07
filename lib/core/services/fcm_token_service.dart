import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../ui/app_messenger.dart';

/// Top-level background FCM handler required by FlutterFire when messages arrive
/// while the app is terminated or backgrounded.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase google-services.json not configured yet.
  }
}

/// Persists, refreshes, and cleans up Firebase Cloud Messaging (FCM) device tokens
/// in `public.user_fcm_tokens` for the authenticated user, and initializes native
/// Firebase messaging cleanly (degrading gracefully until `google-services.json` is added).
class FcmTokenService {
  FcmTokenService(this._client);

  final SupabaseClient _client;

  static bool _initialized = false;
  static StreamSubscription<String>? _refreshSub;
  static StreamSubscription<RemoteMessage>? _foregroundSub;

  static String get currentPlatform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'web',
    };
  }

  /// Safely initializes Firebase & FCM handlers on mobile builds.
  /// No-ops gracefully if `google-services.json` / Firebase config is absent.
  static Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      if (Firebase.apps.isEmpty) return;

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final notif = message.notification;
        final title = notif?.title?.trim() ?? '';
        final body = notif?.body?.trim() ?? '';
        final text = [
          if (title.isNotEmpty) title,
          if (body.isNotEmpty) body,
        ].join(' · ');
        if (text.isNotEmpty) {
          showAppSnackBar(text);
        }
      });

      _initialized = true;
    } catch (_) {
      // App still runs normally if Firebase google-services.json is not yet added.
    }
  }

  /// Fetches the active device FCM token and syncs it to `public.user_fcm_tokens`,
  /// while keeping `onTokenRefresh` synchronized for the signed-in user.
  static Future<void> syncCurrentUserToken(
    SupabaseClient client, {
    String? appVersion,
  }) async {
    if (kIsWeb || client.auth.currentUser == null) return;
    try {
      if (Firebase.apps.isEmpty) {
        await initialize();
      }
      if (Firebase.apps.isEmpty) return;

      final messaging = FirebaseMessaging.instance;
      // FCM v1 token endpoint requires the FCM registration token rather than FID.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      await FcmTokenService(client).registerToken(token, appVersion: appVersion);

      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((newToken) {
        if (client.auth.currentUser != null) {
          unawaited(FcmTokenService(client).registerToken(newToken, appVersion: appVersion));
        }
      });
    } catch (_) {
      // Never block sign-in or session hydration if push registration fails.
    }
  }

  /// Upserts [token] for the signed-in user into `public.user_fcm_tokens`.
  Future<void> registerToken(
    String? token, {
    String? appVersion,
  }) async {
    final trimmed = token?.trim() ?? '';
    final uid = _client.auth.currentUser?.id;
    if (uid == null || trimmed.isEmpty) return;

    await _client.from('user_fcm_tokens').upsert(
      {
        'user_id': uid,
        'token': trimmed,
        'platform': currentPlatform,
        if (appVersion != null && appVersion.trim().isNotEmpty) 'app_version': appVersion.trim(),
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,token',
    );
  }

  /// Removes [token] (or all tokens on the current platform when [token] is null)
  /// before signing out or deleting an account.
  Future<void> unregisterToken({String? token}) async {
    await _refreshSub?.cancel();
    _refreshSub = null;

    final uid = _client.auth.currentUser?.id;
    if (uid != null) {
      final query = _client.from('user_fcm_tokens').delete().eq('user_id', uid);
      if (token != null && token.trim().isNotEmpty) {
        await query.eq('token', token.trim());
      } else {
        await query.eq('platform', currentPlatform);
      }
    }

    if (!kIsWeb && Firebase.apps.isNotEmpty) {
      try {
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
    }
  }
}
