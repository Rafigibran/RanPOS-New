import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/env_config.dart';

/// Supabase client bootstrap. Initialization only happens when the
/// build received SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define.
/// Without them the app stays fully offline and every sync call
/// reports "not configured" instead of crashing.
class SupabaseConfig {
  static bool _initialized = false;
  static bool get initialized => _initialized;

  static Future<void> initIfConfigured() async {
    if (!supabaseConfigured || _initialized) return;
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabaseAnonKey,
      );
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  static SupabaseClient? get client {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }
}
