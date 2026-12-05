import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/permissions.dart';
import '../data/pos_service.dart';
import '../data/repository.dart';

/// The operator for the whole app. There is no login: the app
/// opens straight to the cashier, and the operator is the owner
/// staff row when one exists, otherwise a built-in owner. Every
/// screen reads the same name and role, so receipts, reports,
/// and the activity log always carry one consistent actor.
class SessionUser {
  final String staffId;
  final String name;
  final StaffRole role;
  final String? outletId;
  const SessionUser({
    required this.staffId,
    required this.name,
    required this.role,
    this.outletId,
  });

  Map<String, String> toMap() => {
    'id': staffId,
    'name': name,
    'role': role.name,
  };
}

/// The operator, resolved once at startup. Never null in
/// practice: main() always supplies either a staff row or the
/// built-in owner.
final currentSessionProvider = StateProvider<SessionUser?>((_) => null);

final repoProvider = Provider<Repository>((_) => Repository());
final posProvider = Provider<PosService>((_) => PosService());

/// Bump this after any mutation so FutureBuilder screens reload.
final refreshProvider = StateProvider<int>((_) => 0);

/// 'system' or a language code from L.supported.
final languageProvider = StateProvider<String>((_) => 'system');

/// Light or dark, persisted in app_settings under theme_mode.
final themeModeProvider = StateProvider<ThemeMode>((_) => ThemeMode.light);

/// Operator display name and role name, mirroring the session
/// above for screens that only need the map form.
final staffSessionProvider = StateProvider<Map<String, String>?>((_) => null);

/// Business settings loaded from the local database, refreshed on bump.
final businessProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  ref.watch(refreshProvider);
  return ref.read(repoProvider).business();
});
