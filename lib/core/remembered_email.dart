import 'package:shared_preferences/shared_preferences.dart';

/// The email address used at the last successful email sign-in.
/// Only the address is remembered, never a password or PIN, so
/// the next visit only asks for the password. Stored on the
/// device with the same preferences store as the owner-known
/// flag used by the login screen.
const String rememberedEmailKey = 'ranpos_last_email';

Future<String?> loadRememberedEmail() async {
  try {
    return (await SharedPreferences.getInstance()).getString(
      rememberedEmailKey,
    );
  } catch (_) {
    return null;
  }
}

Future<void> saveRememberedEmail(String email) async {
  final trimmed = email.trim();
  if (trimmed.isEmpty) return;
  try {
    await (await SharedPreferences.getInstance()).setString(
      rememberedEmailKey,
      trimmed,
    );
  } catch (_) {}
}
