import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/remembered_email.dart';
import 'package:ranpos/data/auth_service.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Round 8, offline edition: password recovery happens on the
/// phone with an Owner or Manager PIN, and the sign-in form
/// remembers the last used email. There is no reset email and
/// no hosted reset page anymore.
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

  group('offline password recovery', () {
    test('in-app password change updates only the local hash', () async {
      final store = MemoryStore();
      final auth = AuthService(store: store);
      final created = await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      await auth.changePassword(
        created.staff['id'] as String,
        'pemilik@usaha.id',
        'rahasia1',
        'baru1234',
      );
      final staff = await auth.signInWithEmail('pemilik@usaha.id', 'baru1234');
      expect(staff['id'], created.staff['id']);
    });

    test('a locked account is unlocked by the PIN reset', () async {
      final store = MemoryStore();
      final auth = AuthService(store: store);
      await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      for (var i = 0; i < 5; i++) {
        try {
          await auth.signInWithEmail('pemilik@usaha.id', 'salah123');
        } catch (_) {}
      }
      await expectLater(
        auth.signInWithEmail('pemilik@usaha.id', 'rahasia1'),
        throwsA(predicate((e) => e.toString().contains('terkunci'))),
      );
      await auth.resetPasswordByOwnerPin(
        email: 'pemilik@usaha.id',
        ownerPin: '1234',
        newPassword: 'baru1234',
      );
      final staff = await auth.signInWithEmail('pemilik@usaha.id', 'baru1234');
      expect(staff['email'], 'pemilik@usaha.id');
    });

    test('the login screen offers the PIN reset, never an email link', () {
      final text = File('lib/ui/screens/login.dart').readAsStringSync();
      expect(text, contains('resetPasswordByOwnerPin'));
      expect(text, contains('Atur ulang kata sandi'));
      expect(text, isNot(contains('resetPasswordForEmail')));
      expect(text, isNot(contains('Kirim ulang email konfirmasi')));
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
}
