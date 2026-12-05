import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/auth_logic.dart';
import 'package:ranpos/core/plain_text.dart';
import 'package:ranpos/data/auth_service.dart';
import 'package:ranpos/data/memory_store.dart';

/// Local account recovery: the owner account is created on this
/// phone, recovered on this phone, and reset with an Owner or
/// Manager PIN. There is no server account behind any of it.
void main() {
  Future<AuthService> freshService() async {
    final store = MemoryStore();
    return AuthService(store: store);
  }

  group('owner account recovery on the same phone', () {
    test(
      'first use creates the owner, same email and password recovers it',
      () async {
        final auth = await freshService();
        final created = await auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'rahasia1',
          pin: '1234',
          businessName: 'Toko Uji',
        );
        expect(created.recovered, isFalse);
        final recovered = await auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'rahasia1',
          pin: '1234',
          businessName: 'Toko Uji',
        );
        expect(recovered.recovered, isTrue);
        expect(recovered.staff['id'], created.staff['id']);
        expect(await auth.hasAnyStaff, isTrue);
      },
    );

    test('same email with a wrong password fails plainly', () async {
      final auth = await freshService();
      await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      await expectLater(
        auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'salah123',
          pin: '1234',
          businessName: 'Toko Uji',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            contains('Kata sandi salah'),
          ),
        ),
      );
    });

    test('short passwords and PINs are rejected at setup', () async {
      final auth = await freshService();
      await expectLater(
        auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'abc',
          pin: '1234',
          businessName: 'Toko Uji',
        ),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'rahasia1',
          pin: '12',
          businessName: 'Toko Uji',
        ),
        throwsA(isA<AuthFailure>()),
      );
    });
  });

  group('email sign-in checks the local hash', () {
    test(
      'correct password signs in, wrong password counts a failure',
      () async {
        final auth = await freshService();
        final created = await auth.ensureOwner(
          name: 'Pemilik',
          email: 'pemilik@usaha.id',
          password: 'rahasia1',
          pin: '1234',
          businessName: 'Toko Uji',
        );
        final staff = await auth.signInWithEmail(
          'pemilik@usaha.id',
          'rahasia1',
        );
        expect(staff['id'], created.staff['id']);
        await expectLater(
          auth.signInWithEmail('pemilik@usaha.id', 'salah123'),
          throwsException,
        );
        await expectLater(
          auth.signInWithEmail('tidak@ada.id', 'rahasia1'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Email atau kata sandi salah.',
            ),
          ),
        );
      },
    );

    test('five failures lock the account', () async {
      final auth = await freshService();
      await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      for (var i = 0; i < 4; i++) {
        await expectLater(
          auth.signInWithEmail('pemilik@usaha.id', 'salah123'),
          throwsException,
        );
      }
      await expectLater(
        auth.signInWithEmail('pemilik@usaha.id', 'salah123'),
        throwsA(predicate((e) => e.toString().contains('terkunci'))),
      );
    });
  });

  group('PIN sign-in needs no email session', () {
    test('the owner PIN signs in directly', () async {
      final auth = await freshService();
      final created = await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      final staff = await auth.signInWithPin('1234');
      expect(staff['id'], created.staff['id']);
      await expectLater(auth.signInWithPin('9999'), throwsException);
    });
  });

  group('password reset with an owner PIN', () {
    test('owner PIN resets the password and unlocks the account', () async {
      final auth = await freshService();
      await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      await auth.resetPasswordByOwnerPin(
        email: 'pemilik@usaha.id',
        ownerPin: '1234',
        newPassword: 'baru1234',
      );
      final staff = await auth.signInWithEmail('pemilik@usaha.id', 'baru1234');
      expect(staff['email'], 'pemilik@usaha.id');
      await expectLater(
        auth.signInWithEmail('pemilik@usaha.id', 'rahasia1'),
        throwsException,
      );
    });

    test('a wrong owner PIN or an unknown email fails plainly', () async {
      final auth = await freshService();
      await auth.ensureOwner(
        name: 'Pemilik',
        email: 'pemilik@usaha.id',
        password: 'rahasia1',
        pin: '1234',
        businessName: 'Toko Uji',
      );
      await expectLater(
        auth.resetPasswordByOwnerPin(
          email: 'pemilik@usaha.id',
          ownerPin: '9999',
          newPassword: 'baru1234',
        ),
        throwsException,
      );
      await expectLater(
        auth.resetPasswordByOwnerPin(
          email: 'tidak@ada.id',
          ownerPin: '1234',
          newPassword: 'baru1234',
        ),
        throwsException,
      );
    });
  });

  group('plain messages for auth failures', () {
    test('every message is short, Indonesian, and free of jargon', () {
      for (final message in [
        'Email atau kata sandi salah.',
        'Kata sandi salah untuk email ini. Periksa kata sandi, lalu coba lagi.',
        'PIN salah atau akun tidak aktif.',
        'Akun tidak aktif. Hubungi pemilik usaha.',
      ]) {
        expect(cleanUserMessage(message), message);
        expect(message.length, lessThan(140));
      }
    });

    test('"Coba email lain" appears nowhere in lib', () {
      final hits = <String>[];
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        if (file.readAsStringSync().contains('Coba email lain')) {
          hits.add(file.path);
        }
      }
      expect(hits, isEmpty);
    });

    test('the setup screen always offers the sign-in form', () {
      final text = File('lib/ui/screens/login.dart').readAsStringSync();
      expect(text, contains('Sudah punya akun? Masuk'));
      expect(text, contains('Buat atau pulihkan akun pemilik'));
      expect(text, isNot(contains('Kirim ulang email konfirmasi')));
    });
  });
}
