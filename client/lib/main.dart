import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/router/app_router.dart';
import 'package:client/core/theme/splode_theme.dart';
import 'package:client/data/services/settings_storage_service.dart';
import 'package:client/domain/models/app_settings.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';
import 'package:client/presentation/social/widgets/social_realtime_host.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');
  await Supabase.initialize(
    url: EnvConfig.supabaseUrl,
    publishableKey: EnvConfig.supabaseAnonKey,
  );
  AppSettings initialSettings = const AppSettings();
  try {
    initialSettings = await SettingsStorageService().loadSettings();
  } catch (_) {}

  runApp(
    ProviderScope(
      overrides: [
        initialSettingsProvider.overrideWithValue(initialSettings),
      ],
      child: const SplodeApp(),
    ),
  );
}

class SplodeApp extends ConsumerWidget {
  const SplodeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Splode.io',
      theme: buildSplodeDarkTheme(context),
      routerConfig: router,
      builder: (context, child) => SocialRealtimeHost(
        router: router,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
