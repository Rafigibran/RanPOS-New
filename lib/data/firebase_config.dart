import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/env_config.dart';

/// Firebase bootstrap for reset and verification emails only.
/// Options come from --dart-define values, so no
/// google-services.json is needed: the app is configured
/// entirely from the build. When the values are missing,
/// Firebase stays off and the Supabase email flows are used.
class FirebaseConfig {
  static bool _initialized = false;
  static bool get initialized => _initialized;

  static Future<void> initIfConfigured() async {
    if (!firebaseConfigured || _initialized) return;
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
    } catch (_) {
      _initialized = false;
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
