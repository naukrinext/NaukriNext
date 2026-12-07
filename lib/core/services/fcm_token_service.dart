import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists and cleans up Firebase Cloud Messaging (FCM) device tokens in
/// `public.user_fcm_tokens` for the authenticated user.
///
/// To activate native push delivery after placing `android/app/google-services.json`
/// and adding `firebase_core` + `firebase_messaging` to `pubspec.yaml`, pass the
/// token returned by `FirebaseMessaging.instance.getToken()` into [registerToken].
class FcmTokenService {
  FcmTokenService(this._client);

  final SupabaseClient _client;

  static String get currentPlatform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'web',
    };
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
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;

    final query = _client.from('user_fcm_tokens').delete().eq('user_id', uid);
    if (token != null && token.trim().isNotEmpty) {
      await query.eq('token', token.trim());
    } else {
      await query.eq('platform', currentPlatform);
    }
  }
}
