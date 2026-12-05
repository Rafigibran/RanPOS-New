import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ranpos/core/env_config.dart';
import 'package:ranpos/data/auth_bridge_service.dart';

/// Round 9: Firebase Auth for reset and verification emails only.
/// Supabase Auth stays the sign-in system. The app proves an
/// email action to Firebase, then the firebase-auth-sync Edge
/// Function copies the result to the Supabase account. These
/// tests cover the app side of the sync call and the wiring that
/// routes reset and recovery through Firebase when configured.
void main() {
  AuthBridgeService serviceWith(http.Response response) {
    return AuthBridgeService(
      client: MockClient((_) async => response),
      functionUrl: Uri.parse('https://example.supabase.co/functions/v1/x'),
      anonKey: 'test-key',
    );
  }

  group('Auth bridge service', () {
    test('confirm-email posts the action and token', () async {
      late http.Request seen;
      final service = AuthBridgeService(
        client: MockClient((request) async {
          seen = request;
          return http.Response('{"ok": true}', 200);
        }),
        functionUrl: Uri.parse('https://example.supabase.co/functions/v1/x'),
        anonKey: 'test-key',
      );
      expect(await service.confirmEmail('token-abc'), isTrue);
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['action'], 'confirm-email');
      expect(body['idToken'], 'token-abc');
      expect(body.containsKey('password'), isFalse);
    });

    test('sync-password posts the token and the new password', () async {
      late http.Request seen;
      final service = AuthBridgeService(
        client: MockClient((request) async {
          seen = request;
          return http.Response('{"ok": true}', 200);
        }),
        functionUrl: Uri.parse('https://example.supabase.co/functions/v1/x'),
        anonKey: 'test-key',
      );
      expect(await service.syncPassword('token-abc', 'baru123'), isTrue);
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['action'], 'sync-password');
      expect(body['password'], 'baru123');
    });

    test('404 and 501 mean the sync service is not ready', () async {
      for (final status in [404, 501]) {
        final service = serviceWith(http.Response('{"error":"x"}', status));
        await expectLater(
          service.confirmEmail('t'),
          throwsA(isA<AuthBridgeUnavailable>()),
        );
        await expectLater(
          service.syncPassword('t', 'baru123'),
          throwsA(isA<AuthBridgeUnavailable>()),
        );
      }
    });

    test('401 is a plain failure, not an unavailable service', () async {
      final service = serviceWith(http.Response('{"error":"x"}', 401));
      await expectLater(service.confirmEmail('t'), throwsA(isA<Exception>()));
    });

    test('a non-ok reply is a plain failure', () async {
      final service = serviceWith(http.Response('{"ok": false}', 200));
      await expectLater(service.confirmEmail('t'), throwsA(isA<Exception>()));
    });
  });

  group('Firebase wiring', () {
    test('Firebase is off in test builds, so Supabase flows apply', () {
      expect(firebaseConfigured, isFalse);
    });

    test('reset routes through Firebase when it initialized', () {
      final source = File('lib/data/auth_service.dart').readAsStringSync();
      expect(source, contains('FirebaseConfig.initialized'));
      expect(source, contains('FirebaseAuthService().sendPasswordReset'));
      expect(source, contains('resetPasswordForEmail'));
    });

    test('login heals a Firebase reset on the next sign-in', () {
      final source = File('lib/ui/screens/login.dart').readAsStringSync();
      expect(source, contains('_attemptEmailSignIn'));
      expect(source, contains('recoverPasswordViaFirebase'));
      expect(source, contains('verifyEmailViaFirebase'));
    });

    test('the app initializes Firebase next to Supabase', () {
      final source = File('lib/main.dart').readAsStringSync();
      expect(source, contains('FirebaseConfig.initIfConfigured'));
    });

    test('the workflow passes the Firebase build values', () {
      final workflow = File('docs/workflows/flutter-ci.yml').readAsStringSync();
      expect(workflow, contains('FIREBASE_API_KEY'));
      expect(workflow, contains('FIREBASE_PROJECT_ID'));
      expect(workflow, contains('--dart-define=FIREBASE_API_KEY='));
    });

    test('the sync function rejects unverified email confirmation', () {
      final source = File(
        'supabase/functions/firebase-auth-sync/index.ts',
      ).readAsStringSync();
      expect(source, contains('emailVerified'));
      expect(source, contains('email_confirm: true'));
      expect(source, isNot(contains('SUPABASE_SERVICE_ROLE_KEY = "')));
    });

    test('the domain handler page has no real keys', () {
      final page = File('docs/firebase-action.html').readAsStringSync();
      expect(page, contains('ISI-DENGAN-FIREBASE-API-KEY'));
      expect(page, contains('ISI-DENGAN-ANON-KEY-RANPOS'));
      expect(page, isNot(contains('eyJ')));
    });

    test('the committed google-services file matches this app', () {
      final raw = File('android/app/google-services.json').readAsStringSync();
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      final clients = parsed['client'] as List<dynamic>;
      expect(clients, isNotEmpty);
      final first = clients.first as Map<String, dynamic>;
      final info = first['client_info'] as Map<String, dynamic>;
      final android = info['android_client_info'] as Map<String, dynamic>;
      expect(android['package_name'], 'com.rafdevplay.ranpos');
      expect(parsed['project_info'], isNotNull);
      final settings = File('android/settings.gradle.kts').readAsStringSync();
      expect(settings, contains('com.google.gms.google-services'));
      // 4.4.4 is the current 4.4 line, stated compatible with
      // AGP 8.x and the Firebase BoM; 4.4.2 failed the CI APK
      // build (run #17, only the Build APK step red).
      expect(settings, contains('version "4.4.4"'));
      // Kotlin 2.4.21 reads the Kotlin 2.4 metadata of the Firebase
      // Android BoM 35 libraries; 2.2.20 failed the CI APK build
      // with "was compiled with an incompatible version of Kotlin".
      expect(
        settings,
        contains('org.jetbrains.kotlin.android") version "2.4.21"'),
      );
      final appBuild = File('android/app/build.gradle.kts').readAsStringSync();
      expect(appBuild, contains('com.google.gms.google-services'));
      // Kotlin 2.4 rejects the String form of kotlinOptions.jvmTarget;
      // the compilerOptions DSL is required.
      expect(appBuild, contains('compilerOptions'));
      expect(appBuild, contains('JvmTarget.JVM_17'));
      expect(appBuild, isNot(contains('kotlinOptions {')));
    });
  });
}
