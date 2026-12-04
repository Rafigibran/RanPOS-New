import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/permissions.dart';
import '../core/plans.dart';
import '../data/pos_service.dart';
import '../data/repository.dart';

/// The signed-in user for the whole app. Kept in one place so
/// every screen reads the same name and role, and so permissions
/// are enforced from the session, not from a per-screen guess.
class SessionUser {
  final String staffId;
  final String name;
  final StaffRole role;
  final String? email;
  final String? outletId;
  const SessionUser({
    required this.staffId,
    required this.name,
    required this.role,
    this.email,
    this.outletId,
  });

  Map<String, String> toMap() => {
    'id': staffId,
    'name': name,
    'role': role.name,
    if (email != null) 'email': email!,
  };
}

SessionUser sessionFromStaff(Map<String, dynamic> staff) => SessionUser(
  staffId: staff['id'] as String,
  name: staff['name'] as String,
  role: roleFromName(staff['role'] as String?),
  email: staff['email'] as String?,
  outletId: staff['outlet_id'] as String?,
);

final currentSessionProvider = StateProvider<SessionUser?>((_) => null);

/// True when the app was auto-locked for inactivity, so the login
/// screen can say so instead of looking like a fresh start.
final autoLockedProvider = StateProvider<bool>((_) => false);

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

/// Business settings loaded from Supabase, refreshed on bump.
final businessProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  ref.watch(refreshProvider);
  return ref.read(repoProvider).business();
});

/// Current subscription plan limits, refreshed on bump.
final planProvider = FutureProvider<PlanLimits>((ref) async {
  ref.watch(refreshProvider);
  final plan = await ref.read(posProvider).currentPlan();
  return planLimits[plan]!;
});
