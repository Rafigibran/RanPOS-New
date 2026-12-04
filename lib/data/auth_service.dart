import '../core/auth_logic.dart';
import '../core/permissions.dart';
import 'store.dart';
import 'supabase_config.dart';

/// Login over Supabase only. Email login goes through Supabase
/// Auth first, then the staff row for that email is checked.
/// Staff PIN works only after an email session exists. No
/// password or PIN is ever stored as plain text. Failed attempts
/// lock the account for five minutes after five failures.
class AuthService {
  final DataStore _store;

  AuthService({DataStore? store}) : _store = store ?? createStore();

  Future<bool> get hasAnyStaff async => (await _staff()).isNotEmpty;

  Future<List<Map<String, dynamic>>> _staff() async =>
      _store.list('staff_users', orderBy: 'name');

  Future<Map<String, dynamic>?> _staffByEmail(String email) async {
    final wanted = email.trim().toLowerCase();
    for (final s in await _staff()) {
      if ((s['email'] as String? ?? '').toLowerCase() == wanted) return s;
    }
    return null;
  }

  Future<void> _logActivity(
    String actorName,
    String actorRole,
    String action,
    String detail,
  ) async {
    await _store.insert('activity_log', {
      'id': newId(),
      'actor_name': actorName,
      'actor_role': actorRole,
      'action': action,
      'detail': detail,
      'created_at': nowIso(),
    });
  }

  Future<void> _recordLoginAttempt({
    String? staffId,
    required String identifier,
    required bool success,
  }) async {
    await _store.insert('login_attempts', {
      'id': newId(),
      'staff_id': staffId,
      'identifier': identifier,
      'success': success ? 1 : 0,
      'created_at': nowIso(),
    });
  }

  Future<void> _setStaffLock(
    String staffId,
    int failedAttempts,
    String? lockedUntil,
  ) async {
    await _store.update('staff_users', staffId, {
      'failed_attempts': failedAttempts,
      'locked_until': lockedUntil,
    });
  }

  Future<void> _touchStaffLogin(String staffId) async {
    await _store.update('staff_users', staffId, {
      'last_login_at': nowIso(),
      'failed_attempts': 0,
      'locked_until': null,
    });
  }

  Future<Map<String, dynamic>> ensureOwner({
    required String name,
    required String email,
    required String password,
    required String pin,
    required String businessName,
  }) async {
    if ((await _staff()).isNotEmpty) {
      throw Exception('Akun pemilik sudah ada. Masuk dengan akun itu.');
    }
    if (!isValidPassword(password)) {
      throw Exception('Kata sandi minimal 6 karakter.');
    }
    if (!isValidPin(pin)) {
      throw Exception('PIN harus 4 sampai 6 angka.');
    }
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception('Akun belum siap. Coba lagi nanti.');
    }
    try {
      await client.auth.signUp(email: email.trim(), password: password);
    } catch (_) {
      throw Exception(
        'Email atau kata sandi tidak bisa dipakai. Coba email lain.',
      );
    }
    if (client.auth.currentUser == null) {
      try {
        await client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
      } catch (_) {
        throw Exception('Akun tidak bisa dibuat. Coba lagi nanti.');
      }
    }
    if (client.auth.currentUser == null) {
      throw Exception('Akun tidak bisa dibuat. Coba lagi nanti.');
    }
    final id = newId();
    final row = {
      'id': id,
      'name': name.trim(),
      'email': email.trim(),
      'role': 'owner',
      'pin_hash': hashCredentialHex(pin.trim(), id),
      'password_hash': hashCredentialHex(password, email.trim().toLowerCase()),
      'outlet_id': null,
      'is_active': 1,
      'last_login_at': null,
      'created_at': nowIso(),
      'failed_attempts': 0,
      'locked_until': null,
    };
    await _store.insert('staff_users', row);
    await _logActivity(name.trim(), 'Owner', 'Buat akun pemilik', '');
    return row;
  }

  Future<Map<String, dynamic>> signInWithEmail(
    String email,
    String password,
  ) async {
    final trimmedEmail = email.trim();
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception('Email atau kata sandi salah.');
    }
    try {
      await client.auth.signInWithPassword(
        email: trimmedEmail,
        password: password,
      );
    } catch (_) {
      try {
        await _recordLoginAttempt(identifier: trimmedEmail, success: false);
      } catch (_) {}
      throw Exception('Email atau kata sandi salah.');
    }
    final local = await _staffByEmail(trimmedEmail);
    if (local == null) {
      try {
        await _recordLoginAttempt(identifier: trimmedEmail, success: false);
      } catch (_) {}
      throw Exception('Email atau kata sandi salah.');
    }
    return _checkCredential(
      local,
      hashCredentialHex(password, trimmedEmail.toLowerCase()),
      'password_hash',
      trimmedEmail,
    );
  }

  Future<Map<String, dynamic>> signInWithPin(String pin) async {
    if (SupabaseConfig.client?.auth.currentUser == null) {
      throw Exception('Masuk dengan email dulu sebelum memakai PIN.');
    }
    final staff = await _staff();
    for (final s in staff) {
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      final expected = hashCredentialHex(pin.trim(), s['id'] as String);
      if (expected == hash) {
        return _checkCredential(
          s,
          expected,
          'pin_hash',
          s['name']?.toString() ?? '',
        );
      }
    }
    await _recordLoginAttempt(identifier: 'PIN', success: false);
    throw Exception('PIN salah atau akun tidak aktif.');
  }

  Future<Map<String, dynamic>> _checkCredential(
    Map<String, dynamic> staff,
    String expected,
    String field,
    String identifier,
  ) async {
    final now = DateTime.now();
    final lockedUntilRaw = staff['locked_until'] as String?;
    final lockedUntil = lockedUntilRaw == null
        ? null
        : DateTime.tryParse(lockedUntilRaw);
    final failed = intVal(staff['failed_attempts']);
    if (isLockedOut(failed, lockedUntil, now)) {
      throw Exception(lockoutMessage(lockedUntil, now));
    }
    if (intVal(staff['is_active']) != 1) {
      throw Exception('Akun tidak aktif. Hubungi pemilik usaha.');
    }
    final stored = staff[field] as String?;
    if (stored == null || stored.isEmpty || stored != expected) {
      final nextFailed = failed + 1;
      String? lockUntil;
      if (nextFailed >= maxFailedAttempts) {
        lockUntil = now.add(lockoutDuration).toIso8601String();
      }
      await _setStaffLock(staff['id'] as String, nextFailed, lockUntil);
      await _recordLoginAttempt(
        staffId: staff['id'] as String,
        identifier: identifier,
        success: false,
      );
      if (lockUntil != null) {
        throw Exception(lockoutMessage(DateTime.parse(lockUntil), now));
      }
      throw Exception(
        field == 'pin_hash'
            ? 'PIN salah. Sisa percobaan: ${maxFailedAttempts - nextFailed}.'
            : 'Email atau kata sandi salah. Sisa percobaan: ${maxFailedAttempts - nextFailed}.',
      );
    }
    await _touchStaffLogin(staff['id'] as String);
    await _recordLoginAttempt(
      staffId: staff['id'] as String,
      identifier: identifier,
      success: true,
    );
    await _logActivity(
      staff['name'] as String,
      staff['role'] as String,
      'Masuk',
      field == 'pin_hash' ? 'Masuk dengan PIN' : 'Masuk dengan email',
    );
    return staff;
  }

  /// Verify an Owner or Manager PIN for approvals. Returns the
  /// approver name, or null when the PIN does not belong to an
  /// approver. Locked and inactive accounts never approve.
  Future<String?> verifyApproverPin(String pin) async {
    final staff = await _staff();
    final now = DateTime.now();
    for (final s in staff) {
      final role = roleFromName(s['role'] as String?);
      if (!Permissions.canApproveDiscount(role)) continue;
      if (intVal(s['is_active']) != 1) continue;
      final lockedUntilRaw = s['locked_until'] as String?;
      final lockedUntil = lockedUntilRaw == null
          ? null
          : DateTime.tryParse(lockedUntilRaw);
      if (isLockedOut(intVal(s['failed_attempts']), lockedUntil, now)) {
        continue;
      }
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      if (hashCredentialHex(pin.trim(), s['id'] as String) == hash) {
        return s['name'] as String;
      }
    }
    return null;
  }

  Future<void> changePin(
    String staffId,
    String currentPin,
    String newPin,
  ) async {
    if (!isValidPin(newPin)) {
      throw Exception('PIN baru harus 4 sampai 6 angka.');
    }
    final row = await _store.byId('staff_users', staffId);
    if (row == null) throw Exception('Akun tidak ditemukan.');
    final current = row['pin_hash'] as String?;
    if (current != hashCredentialHex(currentPin.trim(), staffId)) {
      throw Exception('PIN lama salah.');
    }
    await _store.update('staff_users', staffId, {
      'pin_hash': hashCredentialHex(newPin.trim(), staffId),
    });
  }

  Future<void> changePassword(
    String staffId,
    String email,
    String currentPassword,
    String newPassword,
  ) async {
    if (!isValidPassword(newPassword)) {
      throw Exception('Kata sandi baru minimal 6 karakter.');
    }
    final row = await _store.byId('staff_users', staffId);
    if (row == null) throw Exception('Akun tidak ditemukan.');
    final current = row['password_hash'] as String?;
    final expected = hashCredentialHex(
      currentPassword,
      email.trim().toLowerCase(),
    );
    if (current == null || current != expected) {
      throw Exception('Kata sandi lama salah.');
    }
    await _store.update('staff_users', staffId, {
      'password_hash': hashCredentialHex(
        newPassword,
        email.trim().toLowerCase(),
      ),
    });
  }

  Future<void> sendPasswordReset(String email) async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception(
        'Pemulihan kata sandi butuh koneksi akun online. Hubungi pemilik usaha untuk mengatur ulang kata sandi.',
      );
    }
    try {
      await client.auth.resetPasswordForEmail(email.trim());
    } catch (_) {
      throw Exception('Gagal mengirim email pemulihan. Coba lagi nanti.');
    }
  }

  Future<void> signOut(String? name, String? role) async {
    final client = SupabaseConfig.client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {}
    }
    if (name != null) {
      try {
        await _logActivity(name, role ?? '', 'Keluar', '');
      } catch (_) {}
    }
  }

  String? get currentEmail {
    final client = SupabaseConfig.client;
    return client?.auth.currentUser?.email;
  }
}
