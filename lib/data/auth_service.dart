import '../core/auth_logic.dart';
import '../core/permissions.dart';
import 'store.dart';

/// Login against the local staff table only. Email login checks
/// the password hash stored for that email, staff PIN checks the
/// PIN hash stored for that staff row. No password or PIN is
/// ever stored as plain text. Failed attempts lock the account
/// for five minutes after five failures. There is no server
/// account, no email confirmation, and no password reset email:
/// a forgotten password is reset with an Owner or Manager PIN
/// through [resetPasswordByOwnerPin].
///
/// What [AuthService.ensureOwner] produced. [recovered] is true
/// when the email already had a staff row and the typed password
/// matched it, so the existing account was used again.
class EnsureOwnerResult {
  final Map<String, dynamic> staff;
  final bool recovered;
  final bool createdStaffRow;
  const EnsureOwnerResult({
    required this.staff,
    this.recovered = false,
    this.createdStaffRow = false,
  });
}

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

  /// Creates the owner account on first use. When the email
  /// already has a staff row, the typed password must match the
  /// stored hash: a match recovers the existing account, a
  /// mismatch fails with the plain wrong-password message.
  /// Nothing is ever claimed to be created before the staff row
  /// really exists.
  Future<EnsureOwnerResult> ensureOwner({
    required String name,
    required String email,
    required String password,
    required String pin,
    required String businessName,
  }) async {
    if (!isValidPassword(password)) {
      throw const AuthFailure('Kata sandi minimal 6 karakter.');
    }
    if (!isValidPin(pin)) {
      throw const AuthFailure('PIN harus 4 sampai 6 angka.');
    }
    final trimmedEmail = email.trim();
    final existing = await _staffByEmail(trimmedEmail);
    if (existing != null) {
      final expected = hashCredentialHex(password, trimmedEmail.toLowerCase());
      if (existing['password_hash'] != expected) {
        throw const AuthFailure(
          'Kata sandi salah untuk email ini. Periksa kata sandi, lalu coba lagi.',
        );
      }
      return EnsureOwnerResult(staff: existing, recovered: true);
    }
    final id = newId();
    final row = {
      'id': id,
      'name': name.trim(),
      'email': trimmedEmail,
      'role': 'owner',
      'pin_hash': hashCredentialHex(pin.trim(), id),
      'password_hash': hashCredentialHex(password, trimmedEmail.toLowerCase()),
      'outlet_id': null,
      'is_active': 1,
      'last_login_at': null,
      'created_at': nowIso(),
      'failed_attempts': 0,
      'locked_until': null,
    };
    await _store.insert('staff_users', row);
    await _logActivity(name.trim(), 'Owner', 'Buat akun pemilik', '');
    return EnsureOwnerResult(staff: row);
  }

  Future<Map<String, dynamic>> signInWithEmail(
    String email,
    String password,
  ) async {
    final trimmedEmail = email.trim();
    final local = await _staffByEmail(trimmedEmail);
    if (local == null) {
      try {
        await _recordLoginAttempt(identifier: trimmedEmail, success: false);
      } catch (_) {}
      throw const AuthFailure('Email atau kata sandi salah.');
    }
    final expected = hashCredentialHex(password, trimmedEmail.toLowerCase());
    return _checkCredential(local, expected, 'password_hash', trimmedEmail);
  }

  /// PIN login needs no email session: the PIN is checked
  /// against every staff row, and only the row whose salted hash
  /// matches can open. Lockout and active checks still apply.
  Future<Map<String, dynamic>> signInWithPin(String pin) async {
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

  /// Offline password recovery: an Owner or Manager PIN proves
  /// the request, then the password hash for [email] is replaced
  /// and the account is unlocked. There is no reset email. The
  /// PIN is checked against the stored hash directly, without
  /// the lockout check: the reset exists precisely for a locked
  /// account, and the PIN itself is the proof. Inactive
  /// accounts still cannot reset.
  Future<void> resetPasswordByOwnerPin({
    required String email,
    required String ownerPin,
    required String newPassword,
  }) async {
    if (!isValidPassword(newPassword)) {
      throw Exception('Kata sandi baru minimal 6 karakter.');
    }
    String? approver;
    for (final s in await _staff()) {
      final role = roleFromName(s['role'] as String?);
      if (!Permissions.canApproveDiscount(role)) continue;
      if (intVal(s['is_active']) != 1) continue;
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      if (hashCredentialHex(ownerPin.trim(), s['id'] as String) == hash) {
        approver = s['name'] as String;
        break;
      }
    }
    if (approver == null) {
      throw Exception(
        'PIN pemilik salah. Hanya pemilik atau manager yang bisa mengatur ulang kata sandi.',
      );
    }
    final staff = await _staffByEmail(email);
    if (staff == null) {
      throw Exception('Email tidak ditemukan di HP ini.');
    }
    await _store.update('staff_users', staff['id'] as String, {
      'password_hash': hashCredentialHex(
        newPassword,
        email.trim().toLowerCase(),
      ),
      'failed_attempts': 0,
      'locked_until': null,
    });
    await _logActivity(
      approver,
      'Owner',
      'Atur ulang kata sandi',
      'Kata sandi ${staff['name']} diatur ulang dengan PIN pemilik.',
    );
  }

  Future<void> signOut(String? name, String? role) async {
    if (name != null) {
      try {
        await _logActivity(name, role ?? '', 'Keluar', '');
      } catch (_) {}
    }
  }
}
