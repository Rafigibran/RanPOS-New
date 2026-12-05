import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/env_config.dart';
import 'package:ranpos/core/remembered_email.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Round 8: password recovery through the owner's own domain,
/// and the sign-in form remembering the last used email. The
/// live email-to-page-to-sign-in loop cannot run in a unit test,
/// so these tests cover what can be proven here: the remembered
/// email storage, the reset redirect default, and the wiring in
/// source (redirect passed, email remembered on success, no
/// real credential embedded in the hosted reset page).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('remembered email', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('nothing remembered at first', () async {
      expect(await loadRememberedEmail(), isNull);
    });

    test('the last email is remembered and returned', () async {
      await saveRememberedEmail('pemilik@usaha.id');
      expect(await loadRememberedEmail(), 'pemilik@usaha.id');
    });

    test('a newer email replaces the old one', () async {
      await saveRememberedEmail('lama@usaha.id');
      await saveRememberedEmail('baru@usaha.id');
      expect(await loadRememberedEmail(), 'baru@usaha.id');
    });

    test('an empty save never erases the remembered email', () async {
      await saveRememberedEmail('tetap@usaha.id');
      await saveRememberedEmail('   ');
      expect(await loadRememberedEmail(), 'tetap@usaha.id');
    });

    test('whitespace around the email is trimmed', () async {
      await saveRememberedEmail('  rapi@usaha.id  ');
      expect(await loadRememberedEmail(), 'rapi@usaha.id');
    });
  });

  group('reset redirect', () {
    test('the default reset page lives on the owner domain', () {
      expect(
        passwordResetRedirectUrl,
        'https://ranpos.biz.id/reset-password.html',
      );
    });

    test('the reset call passes the redirect to Supabase', () {
      final text = File('lib/data/auth_service.dart').readAsStringSync();
      expect(text, contains('redirectTo: passwordResetRedirectUrl'));
      expect(text, contains('resetPasswordForEmail'));
    });

    test('a proven password syncs the local hash after reset', () {
      // The recovery page changes the Supabase password only, so
      // sign-in must sync the stored hash instead of rejecting a
      // password Supabase just accepted.
      final text = File('lib/data/auth_service.dart').readAsStringSync();
      expect(text, contains('provenHash'));
      expect(text, contains("local['password_hash'] != provenHash"));
    });

    test('in-app password change updates Supabase first', () {
      final text = File('lib/data/auth_service.dart').readAsStringSync();
      expect(text, contains('UserAttributes(password: newPassword)'));
    });
  });

  group('login form remembers the email', () {
    test('the login screen loads and saves the remembered email', () {
      final text = File('lib/ui/screens/login.dart').readAsStringSync();
      expect(text, contains('loadRememberedEmail'));
      expect(text, contains('saveRememberedEmail'));
      expect(text, contains('_rememberEmail'));
    });
  });

  group('hosted reset page', () {
    test('the page uses placeholders, never a real key', () {
      final text = File('docs/reset-password.html').readAsStringSync();
      expect(text, contains('CONTOH.supabase.co'));
      expect(text, contains('ISI-DENGAN-ANON-KEY-RANPOS'));
      expect(text, isNot(contains('eyJ')));
      expect(text, contains('createClient'));
      expect(text, contains('updateUser'));
      expect(text, contains('PASSWORD_RECOVERY'));
    });
  });
}
