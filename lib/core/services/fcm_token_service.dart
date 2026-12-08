import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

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
  static StreamSubscription<RemoteMessage>? _openedSub;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  static void Function(String route)? _routeHandler;
  static String? _pendingRoute;
  static bool _routeReady = false;

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        'naukrinext_alerts',
        'NaukriNext alerts',
        description:
            'Chat messages, hiring updates, and account notifications.',
        importance: Importance.high,
      );

  static String get currentPlatform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'web',
    };
  }

  /// Connects notification taps to the app router. A launch notification may
  /// arrive before MaterialApp is ready, so retain that route until this is set.
  static void setRouteHandler(
    void Function(String route) handler, {
    required bool isReady,
  }) {
    _routeHandler = handler;
    _routeReady = isReady;
    final pending = _pendingRoute;
    if (pending != null && isReady) {
      _pendingRoute = null;
      handler(pending);
    }
  }

  static String _safeRoute(String? rawRoute) {
    final route = rawRoute?.trim() ?? '';
    final uri = Uri.tryParse(route);
    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        !route.startsWith('/') ||
        route.startsWith('//')) {
      return '/seeker';
    }
    if (uri.path == '/seeker' || uri.path.startsWith('/seeker/')) {
      return route;
    }
    if (uri.path == '/recruiter' || uri.path.startsWith('/recruiter/')) {
      return route;
    }
    return '/seeker';
  }

  static void _openRoute(String? rawRoute) {
    final route = _safeRoute(rawRoute);
    final handler = _routeHandler;
    if (handler == null || !_routeReady) {
      _pendingRoute = route;
    } else {
      handler(route);
    }
  }

  /// Safely initializes Firebase & FCM handlers on mobile builds.
  /// No-ops gracefully if `google-services.json` / Firebase config is absent.
  static Future<void> initialize() async {
    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (_initialized || !isMobile) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      if (Firebase.apps.isEmpty) return;

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;

      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) =>
            _openRoute(response.payload),
      );
      final localLaunchDetails = await _localNotifications
          .getNotificationAppLaunchDetails();
      if (localLaunchDetails?.didNotificationLaunchApp == true) {
        _pendingRoute = _safeRoute(
          localLaunchDetails?.notificationResponse?.payload,
        );
      }
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_androidChannel);

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) async {
        final title = message.notification?.title?.trim().isNotEmpty == true
            ? message.notification!.title!.trim()
            : 'NaukriNext notification';
        final body = message.notification?.body?.trim() ?? '';
        final route = _safeRoute(message.data['action_route']?.toString());
        await _localNotifications.show(
          id: message.hashCode & 0x7fffffff,
          title: title,
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'naukrinext_alerts',
              'NaukriNext alerts',
              channelDescription:
                  'Chat messages, hiring updates, and account notifications.',
              importance: Importance.high,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
            ),
            iOS: DarwinNotificationDetails(),
          ),
          payload: route,
        );
      });

      await _openedSub?.cancel();
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _openRoute(message.data['action_route']?.toString());
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _pendingRoute = _safeRoute(
          initialMessage.data['action_route']?.toString(),
        );
      }

      _initialized = true;
    } catch (error) {
      // Push is optional; missing Firebase configuration must not block app startup.
      debugPrint('NaukriNext FCM initialization unavailable: $error');
    }
  }

  /// Fetches the active device FCM token and syncs it to `public.user_fcm_tokens`,
  /// while keeping `onTokenRefresh` synchronized for the signed-in user.
  static Future<void> syncCurrentUserToken(
    SupabaseClient client, {
    String? appVersion,
  }) async {
    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!isMobile || client.auth.currentUser == null) return;
    try {
      if (Firebase.apps.isEmpty) {
        await initialize();
      }
      if (Firebase.apps.isEmpty) return;

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      // FCM v1 token endpoint requires the FCM registration token rather than FID.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      await FcmTokenService(
        client,
      ).registerToken(token, appVersion: appVersion);

      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((newToken) {
        if (client.auth.currentUser != null) {
          unawaited(
            FcmTokenService(
              client,
            ).registerToken(newToken, appVersion: appVersion),
          );
        }
      });
    } catch (error) {
      // Never block sign-in or session hydration if push registration fails.
      debugPrint('NaukriNext FCM registration unavailable: $error');
    }
  }

  /// Upserts [token] for the signed-in user into `public.user_fcm_tokens`.
  Future<void> registerToken(String? token, {String? appVersion}) async {
    final trimmed = token?.trim() ?? '';
    final uid = _client.auth.currentUser?.id;
    if (uid == null || trimmed.isEmpty) return;

    await _client.from('user_fcm_tokens').upsert({
      'user_id': uid,
      'token': trimmed,
      'platform': currentPlatform,
      if (appVersion != null && appVersion.trim().isNotEmpty)
        'app_version': appVersion.trim(),
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,token');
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
