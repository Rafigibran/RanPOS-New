// Build-time configuration. Supabase credentials are ONLY read
// from --dart-define values passed by the build (GitHub Actions
// Secrets in CI). They are never written into source code, .env
// files, or this file, and never typed into the app. When no
// values are supplied the app shows one plain setup screen and
// saves nothing locally.
const String supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: '',
);
const String supabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: '',
);

bool get supabaseConfigured =>
    supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
