/// Centralized Environment and Application Configuration.
///
/// Values can be supplied at compile time via `--dart-define`:
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=https://... --dart-define=SUPABASE_ANON_KEY=...
/// ```
/// When running in local development or CI without `--dart-define`, default fallback
/// credentials are used.
class AppConfig {
  AppConfig._();

  // --- App Metadata ---
  static const String appName = 'ExpenCircle';
  static const String appVersion = '1.1.0';
  static const int appBuildNumber = 11;

  // --- Supabase Backend ---
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://kqchjyfnvzfcxvhaonqz.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_r7uEuebZL7Ed74YQzWlTqg_VnmFZ6It',
  );

  // --- Google OAuth Client IDs ---
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '399080992633-83vkmq76bgerotmks2ol10bniofcjq4t.apps.googleusercontent.com',
  );

  static const String googleAndroidClientId = String.fromEnvironment(
    'GOOGLE_ANDROID_CLIENT_ID',
    defaultValue: '399080992633-10o8it0lqlo4dcj4hat30ndu9g3oqjm9.apps.googleusercontent.com',
  );

  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '399080992633-l5k7r4ihs15tgs41c41hktcv8uip9jer.apps.googleusercontent.com',
  );

  // --- Pixabay Cover Photos ---
  static const String pixabayApiKey = String.fromEnvironment(
    'PIXABAY_API_KEY',
    defaultValue: '54231264-d3ff3246617b74558e914701c',
  );

  // --- Feature Flags & Timeouts ---
  static const int apiTimeoutSeconds = 10;
  static const int imageSearchTimeoutSeconds = 5;
  static const int defaultPageSize = 20;

  /// Returns true if Pixabay API key is configured and not placeholder.
  static bool get hasPixabayConfigured =>
      pixabayApiKey.isNotEmpty &&
      pixabayApiKey != 'YOUR_PIXABAY_API_KEY_HERE';
}
