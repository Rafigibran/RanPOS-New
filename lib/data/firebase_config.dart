import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/env_config.dart';

/// Firebase bootstrap for reset and verification emails only.
/// Two config sources, in order:
///
/// 1. Build defines (FIREBASE_* GitHub Secrets). These win when
///    present, and are the only config the web build can use.
/// 2. The native config from android/app/google-services.json,
///    read through the Google Services Gradle plugin. This is
///    what makes the APK work from the committed file alone,
///    with no Firebase Secrets filled.
///
/// When neither source works, Firebase stays off and the
/// Supabase email flows are used.
class FirebaseConfig {
  static bool _initialized = false;
  static bool get initialized => _initialized;

  static Future<void> initIfConfigured() async {
    if (_initialized) return;
    if (firebaseConfigured) {
      try {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: firebaseApiKey,
            appId: firebaseAppId,
            messagingSenderId: firebaseMessagingSenderId,
            projectId: firebaseProjectId,
          ),
        );
        _initialized = true;
        return;
      } catch (_) {
        // Fall through to the native config below.
      }
    }
    if (!kIsWeb) {
      try {
        await Firebase.initializeApp();
        _initialized = true;
      } catch (_) {
        _initialized = false;
      }
    }
  }

  static FirebaseAuth? get auth {
    if (!_initialized) return null;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }
}
