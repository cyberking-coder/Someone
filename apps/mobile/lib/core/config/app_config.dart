import 'dart:convert';

/// Build-time configuration from `--dart-define`. Only public values belong here (PRD §25):
/// the Supabase URL and anon key are public by design; secrets never ship in the app.
enum AppEnv { local, test, development, staging, production }

class ConfigException implements Exception {
  ConfigException(this.problems);
  final List<String> problems;
  @override
  String toString() => 'ConfigException(${problems.join('; ')})';
}

class AppConfig {
  const AppConfig({
    required this.env,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  final AppEnv env;
  final Uri supabaseUrl;
  final String supabaseAnonKey;

  Uri get functionsUrl => supabaseUrl.replace(path: '/functions/v1');

  /// Non-production builds show a "development" label; fake provider output is labelled
  /// separately from what the server reports (see app-config).
  bool get isProduction => env == AppEnv.production;

  static AppConfig fromEnvironment() => parse(
    env: const String.fromEnvironment('APP_ENV'),
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  /// Validates configuration. Production requires HTTPS; a service-role key is refused anywhere.
  static AppConfig parse({
    required String env,
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) {
    final problems = <String>[];
    final parsedEnv = AppEnv.values.where((e) => e.name == env).firstOrNull;
    if (parsedEnv == null) problems.add('APP_ENV must be one of ${AppEnv.values.map((e) => e.name).join(', ')}');
    final url = Uri.tryParse(supabaseUrl);
    if (url == null || !url.hasScheme || url.host.isEmpty) {
      problems.add('SUPABASE_URL is missing or invalid');
    } else if ((parsedEnv == AppEnv.production || parsedEnv == AppEnv.staging) && url.scheme != 'https') {
      problems.add('SUPABASE_URL must use https in ${parsedEnv!.name}');
    }
    if (supabaseAnonKey.length < 20) problems.add('SUPABASE_ANON_KEY is missing');
    if (_looksLikeServiceRole(supabaseAnonKey)) {
      problems.add('SUPABASE_ANON_KEY is a service-role key; it must never be shipped in the app');
    }
    if (problems.isNotEmpty) throw ConfigException(problems);
    return AppConfig(env: parsedEnv!, supabaseUrl: url!, supabaseAnonKey: supabaseAnonKey);
  }

  static bool _looksLikeServiceRole(String key) {
    if (key.startsWith('sb_secret_')) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      return payload.contains('"service_role"');
    } on FormatException {
      return false;
    }
  }
}
