import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/pos_service.dart';
import '../data/repository.dart';

final repoProvider = Provider<Repository>((_) => Repository());
final posProvider = Provider<PosService>((_) => PosService());

/// Bump this after any mutation so FutureBuilder screens reload.
final refreshProvider = StateProvider<int>((_) => 0);

/// 'system' or a language code from L.supported.
final languageProvider = StateProvider<String>((_) => 'system');

/// Light or dark, persisted in app_settings under theme_mode.
final themeModeProvider = StateProvider<ThemeMode>((_) => ThemeMode.light);

/// Signed-in staff display name and role name, null when no PIN
/// session is active. Supabase Auth email sessions are separate.
final staffSessionProvider = StateProvider<Map<String, String>?>((_) => null);

/// Business settings loaded from SQLite, refreshed on bump.
final businessProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  ref.watch(refreshProvider);
  return ref.read(repoProvider).business();
});
