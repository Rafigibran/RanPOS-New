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

/// Firebase is used ONLY for password reset and email
/// verification emails. Sign-in, sessions, and all business data
/// stay on Supabase Auth, whose session is what the database
/// access rules check. Firebase values come from --dart-define
/// values passed by the build (GitHub Actions Secrets), the same
/// pattern as the Supabase values above. When any of them is
/// empty, Firebase stays off and the app falls back to the
/// Supabase reset and confirmation emails.
const String firebaseApiKey = String.fromEnvironment(
  'FIREBASE_API_KEY',
  defaultValue: '',
);
const String firebaseAppId = String.fromEnvironment(
  'FIREBASE_APP_ID',
  defaultValue: '',
);
const String firebaseMessagingSenderId = String.fromEnvironment(
  'FIREBASE_MESSAGING_SENDER_ID',
  defaultValue: '',
);
const String firebaseProjectId = String.fromEnvironment(
  'FIREBASE_PROJECT_ID',
  defaultValue: '',
);

bool get firebaseConfigured =>
    firebaseApiKey.isNotEmpty &&
    firebaseAppId.isNotEmpty &&
    firebaseMessagingSenderId.isNotEmpty &&
    firebaseProjectId.isNotEmpty;

/// The page on the owner's own domain that handles Firebase
/// email action links (password reset and email verification).
/// It must be set as the custom action URL in the Firebase
/// console email templates, and its domain must be listed under
/// Authorized domains in Authentication Settings.
const String firebaseActionUrl = String.fromEnvironment(
  'FIREBASE_ACTION_URL',
  defaultValue: 'https://ranpos.biz.id/firebase-action.html',
);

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
