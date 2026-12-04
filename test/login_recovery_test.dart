import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/auth_logic.dart';
import 'package:ranpos/core/plain_text.dart';

void main() {
  group('auth failure classification', () {
    test('already registered errors are classified as such', () {
      expect(
        classifyAuthFailure(
          'AuthException(message: User already registered, '
          'statusCode: 422, code: user_already_exists)',
        ),
        AuthFailureKind.alreadyRegistered,
      );
      expect(
        classifyAuthFailure('User already registered'),
        AuthFailureKind.alreadyRegistered,
      );
    });

    test('invalid credentials are classified as such', () {
      expect(
        classifyAuthFailure(
          'AuthException(message: Invalid login credentials, '
          'statusCode: 400, code: invalid_credentials)',
        ),
        AuthFailureKind.invalidCredentials,
      );
    });

    test('unconfirmed email is classified as such', () {
      expect(
        classifyAuthFailure(
          'AuthException(message: Email not confirmed, '
          'statusCode: 400, code: email_not_confirmed)',
        ),
        AuthFailureKind.emailNotConfirmed,
      );
    });

    test('network errors are classified as network failures', () {
      expect(
        classifyAuthFailure('SocketException: Failed host lookup'),
        AuthFailureKind.network,
      );
      expect(
        classifyAuthFailure('ClientException: Connection closed'),
        AuthFailureKind.network,
      );
    });

    test('anything else is unknown, never a dead-end message', () {
      expect(
        classifyAuthFailure('Something unexpected happened'),
        AuthFailureKind.unknown,
      );
    });
  });

  group('owner recovery decisions for an already registered email', () {
    test('sign-in succeeds and the staff row exists: enter the app', () {
      expect(
        resolveAlreadyRegistered(signInSucceeded: true, staffRowExists: true),
        OwnerRecoveryOutcome.enterApp,
      );
    });

    test('sign-in succeeds but no staff row: create the missing row', () {
      expect(
        resolveAlreadyRegistered(signInSucceeded: true, staffRowExists: false),
        OwnerRecoveryOutcome.createStaffRow,
      );
    });

    test('sign-in fails: the password is wrong, not the email', () {
      expect(
        resolveAlreadyRegistered(signInSucceeded: false, staffRowExists: false),
        OwnerRecoveryOutcome.wrongPassword,
      );
      expect(
        resolveAlreadyRegistered(signInSucceeded: false, staffRowExists: true),
        OwnerRecoveryOutcome.wrongPassword,
      );
    });
  });

  group('plain messages for auth failures', () {
    test('every message is short, Indonesian, and free of jargon', () {
      for (final kind in AuthFailureKind.values) {
        final message = authFailureMessage(kind);
        expect(message.length, lessThan(160), reason: kind.name);
        expect(message.toLowerCase(), isNot(contains('supabase')));
        expect(message.toLowerCase(), isNot(contains('auth')));
        expect(message, isNot(contains('Exception')));
      }
    });

    test('already registered guides to sign-in, never to another email', () {
      final message = authFailureMessage(AuthFailureKind.alreadyRegistered);
      expect(message, contains('sudah terdaftar'));
      expect(message, contains('Masuk'));
      expect(message, isNot(contains('Coba email lain')));
      expect(message, isNot(contains('email lain')));
    });

    test('unconfirmed email tells the user to check the inbox', () {
      final message = authFailureMessage(AuthFailureKind.emailNotConfirmed);
      expect(message, contains('belum dikonfirmasi'));
      expect(message, contains('kotak masuk'));
    });

    test('cleanUserMessage keeps the new auth sentences intact', () {
      for (final kind in AuthFailureKind.values) {
        final failure = AuthFailure(kind, authFailureMessage(kind));
        expect(cleanUserMessage(failure), authFailureMessage(kind));
      }
    });
  });

  group('no dead-end message for existing accounts remains', () {
    test('"Coba email lain" appears nowhere in lib', () {
      const forbidden = 'Coba email lain';
      final hits = <String>[];
      final libDir = Directory('lib');
      for (final file in libDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        if (file.readAsStringSync().contains(forbidden)) {
          hits.add(file.path);
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the setup screen always offers the sign-in form', () {
      final text = File('lib/ui/screens/login.dart').readAsStringSync();
      expect(text, contains('Sudah punya akun? Masuk'));
      expect(text, contains('_forceSignIn'));
      expect(text, contains('Kirim ulang email konfirmasi'));
      expect(text, contains('Saya sudah konfirmasi, lanjutkan'));
      expect(text, contains('Pulihkan akun pemilik'));
    });
  });
}
