import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/storage/secure_session_storage.dart';
import 'features/auth/data/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  LicenseRegistry.addLicense(() async* {
    final ofl = await rootBundle.loadString('assets/fonts/inter/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], ofl);
  });

  final AppConfig config;
  try {
    config = AppConfig.fromEnvironment();
  } on ConfigException catch (e) {
    runApp(_ConfigErrorApp(problems: e.problems));
    return;
  }

  await Supabase.initialize(
    url: config.supabaseUrl.toString(),
    publishableKey: config.supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      localStorage: SecureSessionStorage(),
      pkceAsyncStorage: SecureAsyncStorage(),
    ),
    debug: false, // never log auth traffic
  );
  final client = Supabase.instance.client;
  final api = ApiClient(
    functionsUrl: config.functionsUrl,
    anonKey: config.supabaseAnonKey,
    accessToken: () => client.auth.currentSession?.accessToken,
  );

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        authRepositoryProvider.overrideWithValue(SupabaseAuthRepository(client: client, api: api)),
      ],
      child: const SomeoneApp(),
    ),
  );
}

/// Shown instead of the app when build configuration is invalid (development builds only print
/// which settings are wrong; values are never shown).
class _ConfigErrorApp extends StatelessWidget {
  const _ConfigErrorApp({required this.problems});
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              kReleaseMode ? 'This build is misconfigured.' : 'Build configuration error:\n${problems.join('\n')}',
            ),
          ),
        ),
      ),
    );
  }
}
