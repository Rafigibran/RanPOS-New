import '../core/permissions.dart';
import 'pos_service.dart';
import 'supabase_config.dart';

/// Authentication: Supabase Auth email/password when configured,
/// local staff PIN when offline. The PIN path never pretends to be
/// cloud auth, and cloud auth never stores a password locally.
class AuthService {
  final PosService _pos = PosService();

  Future<String?> signInWithEmail(String email, String password) async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception(
        'Supabase belum terkonfigurasi. Masuk dengan PIN karyawan untuk mode offline.',
      );
    }
    final res = await client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return res.user?.email;
  }

  Future<void> signOut() async {
    final client = SupabaseConfig.client;
    if (client != null) {
      await client.auth.signOut();
    }
  }

  String? get currentEmail {
    final client = SupabaseConfig.client;
    return client?.auth.currentUser?.email;
  }

  Future<(String name, StaffRole role)?> signInWithPin(String pin) async {
    final staff = await _pos.staff();
    for (final s in staff) {
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      final expected = _pos.hashPin(pin, s['id'] as String);
      if (expected == hash && s['is_active'] == 1) {
        return (s['name'] as String, roleFromName(s['role'] as String?));
      }
    }
    return null;
  }
}
