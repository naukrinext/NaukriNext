import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/router.dart';
import 'app/theme/naukri_theme.dart';
import 'core/cache/local_cache.dart';
import 'core/config/supabase_config.dart';
import 'core/providers/supabase_providers.dart';
import 'core/services/fcm_token_service.dart';
import 'core/ui/app_messenger.dart';
import 'core/utils/web_platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configurePlatformWebApp();
  LucideIcons.forceCompileTimeTreeShaking();

  await Future.wait([
    Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    ),
    LocalAppCache.init(),
    FcmTokenService.initialize(),
  ]);

  runApp(const ProviderScope(child: NaukriNextApp()));
}

class NaukriNextApp extends ConsumerWidget {
  const NaukriNextApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final auth = ref.watch(authControllerProvider);
    FcmTokenService.setRouteHandler(
      (route) => router.go(route),
      isReady: !auth.isLoading,
    );
    return MaterialApp.router(
      title: 'NaukriNext · Jobs, Resdex & Hiring Suite',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      theme: NaukriTheme.light,
      routerConfig: router,
    );
  }
}
