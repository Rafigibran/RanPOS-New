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

/// Where a password recovery email sends the user. The default is
/// the reset page hosted on the owner's own domain. Override it
/// with --dart-define PASSWORD_RESET_URL when the page lives
/// elsewhere. The exact URL must also be allowlisted in the
/// Supabase dashboard under Authentication, URL Configuration,
/// Redirect URLs, or Supabase ignores it.
const String passwordResetRedirectUrl = String.fromEnvironment(
  'PASSWORD_RESET_URL',
  defaultValue: 'https://ranpos.biz.id/reset-password.html',
);
