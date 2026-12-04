import '../core/auth_logic.dart';
import '../core/permissions.dart';
import 'db.dart';
import 'pos_service.dart';
import 'supabase_config.dart';

/// Login that works offline first: staff email and password and
/// staff PIN are checked against the local database. When the
/// build is connected to the online account service, email login
/// also tries that service first. No password or PIN is ever
/// stored as plain text. Failed attempts lock the account for
/// five minutes after five failures.
class AuthService {
  final PosService _pos = PosService();

  Future<bool> get hasAnyStaff async => (await _pos.staff()).isNotEmpty;

  Future<Map<String, dynamic>?> _staffByEmail(String email) async {
    final staff = await _pos.staff();
    final wanted = email.trim().toLowerCase();
    for (final s in staff) {
      if ((s['email'] as String? ?? '').toLowerCase() == wanted) return s;
    }
    return null;
  }

  Future<Map<String, dynamic>> ensureOwner({
    required String name,
    required String email,
    required String password,
    required String pin,
    required String businessName,
  }) async {
    if ((await _pos.staff()).isNotEmpty) {
      throw Exception('Akun pemilik sudah ada. Masuk dengan akun itu.');
    }
    if (!isValidPassword(password)) {
      throw Exception('Kata sandi minimal 6 karakter.');
    }
    if (!isValidPin(pin)) {
      throw Exception('PIN harus 4 sampai 6 angka.');
    }
    final db = await RanDb.instance();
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
    await db.insert('staff_users', row);
    await _pos.logActivity(name.trim(), 'Owner', 'Buat akun pemilik', '');
    return row;
  }

  Future<Map<String, dynamic>> signInWithEmail(
    String email,
    String password,
  ) async {
    final local = await _staffByEmail(email);
    if (local == null) {
      await _pos.recordLoginAttempt(identifier: email.trim(), success: false);
      // Still try the online service when it is connected, so an
      // owner created online can sign in before the first sync.
      if (SupabaseConfig.client != null) {
        try {
          await SupabaseConfig.client!.auth.signInWithPassword(
            email: email.trim(),
            password: password,
          );
        } catch (_) {
          throw Exception('Email atau kata sandi salah.');
        }
      }
      throw Exception('Email atau kata sandi salah.');
    }
    return _checkCredential(
      local,
      hashCredentialHex(password, email.trim().toLowerCase()),
      'password_hash',
      email.trim(),
    );
  }

  Future<Map<String, dynamic>> signInWithPin(String pin) async {
    final staff = await _pos.staff();
    for (final s in staff) {
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      final expected = hashCredentialHex(pin.trim(), s['id'] as String);
      if (expected == hash) {
        return _checkCredential(s, expected, 'pin_hash', s['name'] as String);
      }
    }
    await _pos.recordLoginAttempt(identifier: 'PIN', success: false);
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
    final failed = staff['failed_attempts'] as int? ?? 0;
    if (isLockedOut(failed, lockedUntil, now)) {
      throw Exception(lockoutMessage(lockedUntil, now));
    }
    if (staff['is_active'] != 1) {
      throw Exception('Akun tidak aktif. Hubungi pemilik usaha.');
    }
    final stored = staff[field] as String?;
    if (stored == null || stored.isEmpty || stored != expected) {
      final nextFailed = failed + 1;
      String? lockUntil;
      if (nextFailed >= maxFailedAttempts) {
        lockUntil = now.add(lockoutDuration).toIso8601String();
      }
      await _pos.setStaffLock(staff['id'] as String, nextFailed, lockUntil);
      await _pos.recordLoginAttempt(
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
    await _pos.touchStaffLogin(staff['id'] as String);
    await _pos.recordLoginAttempt(
      staffId: staff['id'] as String,
      identifier: identifier,
      success: true,
    );
    await _pos.logActivity(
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
    final staff = await _pos.staff();
    final now = DateTime.now();
    for (final s in staff) {
      final role = roleFromName(s['role'] as String?);
      if (!Permissions.canApproveDiscount(role)) continue;
      if (s['is_active'] != 1) continue;
      final lockedUntilRaw = s['locked_until'] as String?;
      final lockedUntil = lockedUntilRaw == null
          ? null
          : DateTime.tryParse(lockedUntilRaw);
      if (isLockedOut(s['failed_attempts'] as int? ?? 0, lockedUntil, now)) {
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
    final staff = await _pos.staff();
    final row = staff.where((s) => s['id'] == staffId).toList();
    if (row.isEmpty) throw Exception('Akun tidak ditemukan.');
    final current = row.first['pin_hash'] as String?;
    if (current != hashCredentialHex(currentPin.trim(), staffId)) {
      throw Exception('PIN lama salah.');
    }
    final db = await RanDb.instance();
    await db.update(
      'staff_users',
      {'pin_hash': hashCredentialHex(newPin.trim(), staffId)},
      where: 'id = ?',
      whereArgs: [staffId],
    );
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
    final staff = await _pos.staff();
    final row = staff.where((s) => s['id'] == staffId).toList();
    if (row.isEmpty) throw Exception('Akun tidak ditemukan.');
    final current = row.first['password_hash'] as String?;
    final expected = hashCredentialHex(
      currentPassword,
      email.trim().toLowerCase(),
    );
    if (current == null || current != expected) {
      throw Exception('Kata sandi lama salah.');
    }
    final db = await RanDb.instance();
    await db.update(
      'staff_users',
      {
        'password_hash': hashCredentialHex(
          newPassword,
          email.trim().toLowerCase(),
        ),
      },
      where: 'id = ?',
      whereArgs: [staffId],
    );
  }

  Future<void> sendPasswordReset(String email) async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception(
        'Pemulihan kata sandi butuh koneksi akun online. Hubungi pemilik usaha untuk mengatur ulang kata sandi.',
      );
    }
    await client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOut(String? name, String? role) async {
    final client = SupabaseConfig.client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {
        // Offline sign out still succeeds locally.
      }
    }
    if (name != null) {
      await _pos.logActivity(name, role ?? '', 'Keluar', '');
    }
  }

  String? get currentEmail {
    final client = SupabaseConfig.client;
    return client?.auth.currentUser?.email;
  }
}
