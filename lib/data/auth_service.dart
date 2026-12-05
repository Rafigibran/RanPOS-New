import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/auth_logic.dart';
import '../core/env_config.dart';
import '../core/permissions.dart';
import 'auth_bridge_service.dart';
import 'firebase_auth_service.dart';
import 'firebase_config.dart';
import 'store.dart';
import 'supabase_config.dart';

/// Login over Supabase only. Email login goes through Supabase
/// Auth first, then the staff row for that email is checked.
/// Staff PIN works only after an email session exists. No
/// password or PIN is ever stored as plain text. Failed attempts
/// lock the account for five minutes after five failures.
/// What [AuthService.ensureOwner] produced. [recovered] is true
/// when the email was already registered and the existing account
/// was used again, either because its staff row already existed
/// or because a missing staff row was created for it.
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

  /// Creates the owner account, or recovers it when the email is
  /// already registered. The staff table can only be read by a
  /// signed-in account, so an existing owner is invisible before
  /// sign-in: the old code read an empty table, showed the setup
  /// screen, and then failed sign-up with "try another email".
  /// Here sign-up is only the first attempt. When the email is
  /// already registered, the same email and password are used to
  /// sign in instead. If the staff row exists, it is returned.
  /// If the account exists but its staff row was never created
  /// (an earlier setup stopped half way), the row is created for
  /// the signed-in account and the user is let in. Nothing is
  /// ever claimed to be created before a session and a staff
  /// row really exist.
  Future<EnsureOwnerResult> ensureOwner({
    required String name,
    required String email,
    required String password,
    required String pin,
    required String businessName,
  }) async {
    if (!isValidPassword(password)) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Kata sandi minimal 6 karakter.',
      );
    }
    if (!isValidPin(pin)) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'PIN harus 4 sampai 6 angka.',
      );
    }
    final trimmedEmail = email.trim();
    final client = SupabaseConfig.client;
    if (client == null) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Akun belum siap. Coba lagi nanti.',
      );
    }
    final signedInEmail = client.auth.currentUser?.email?.toLowerCase();
    var alreadyRegistered = signedInEmail == trimmedEmail.toLowerCase();
    if (!alreadyRegistered) {
      // A session for a different email must not leak into this
      // setup: sign out first so the new account owns its rows.
      if (client.auth.currentUser != null) {
        try {
          await client.auth.signOut();
        } catch (_) {}
      }
      try {
        await client.auth.signUp(email: trimmedEmail, password: password);
      } catch (e) {
        final kind = classifyAuthFailure(e.toString());
        if (kind == AuthFailureKind.alreadyRegistered) {
          alreadyRegistered = true;
        } else if (kind == AuthFailureKind.emailNotConfirmed) {
          throw AuthFailure(
            kind,
            authFailureMessage(kind),
            canResendConfirmation: true,
          );
        } else {
          throw AuthFailure(kind, authFailureMessage(kind));
        }
      }
    }
    if (client.auth.currentUser == null) {
      try {
        await client.auth.signInWithPassword(
          email: trimmedEmail,
          password: password,
        );
      } catch (e) {
        final kind = classifyAuthFailure(e.toString());
        if (kind == AuthFailureKind.emailNotConfirmed) {
          throw AuthFailure(
            kind,
            authFailureMessage(kind),
            canResendConfirmation: true,
          );
        }
        if (kind == AuthFailureKind.invalidCredentials) {
          throw const AuthFailure(
            AuthFailureKind.invalidCredentials,
            'Kata sandi salah untuk email ini. Periksa kata sandi, lalu coba lagi.',
          );
        }
        throw AuthFailure(kind, authFailureMessage(kind));
      }
    }
    if (client.auth.currentUser == null) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Akun tidak bisa dibuat. Coba lagi nanti.',
      );
    }
    final existing = await _staffByEmail(trimmedEmail);
    if (existing != null) {
      await _mirrorFirebase(trimmedEmail, password);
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
    await _mirrorFirebase(trimmedEmail, password);
    return EnsureOwnerResult(
      staff: row,
      recovered: alreadyRegistered,
      createdStaffRow: alreadyRegistered,
    );
  }

  /// Mirrors the account to Firebase Auth so reset and
  /// verification emails can go through Firebase. Best effort
  /// only: the Supabase account already works without it, and a
  /// missing mirror is healed at the next sign-in recovery.
  Future<void> _mirrorFirebase(String email, String password) async {
    try {
      await FirebaseAuthService().ensureMirrorUser(email, password);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> signInWithEmail(
    String email,
    String password,
  ) async {
    final trimmedEmail = email.trim();
    final client = SupabaseConfig.client;
    if (client == null) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Email atau kata sandi salah.',
      );
    }
    try {
      await client.auth.signInWithPassword(
        email: trimmedEmail,
        password: password,
      );
    } catch (e) {
      final kind = classifyAuthFailure(e.toString());
      try {
        await _recordLoginAttempt(identifier: trimmedEmail, success: false);
      } catch (_) {}
      throw AuthFailure(
        kind,
        authFailureMessage(kind),
        canResendConfirmation: kind == AuthFailureKind.emailNotConfirmed,
      );
    }
    var local = await _staffByEmail(trimmedEmail);
    if (local == null) {
      // The email account signed in, but no staff row exists for
      // it. This is the orphan case: the owner must recover it
      // through the setup form with the same email and password,
      // which creates the missing row. Never pretend the login
      // failed because of a wrong password.
      try {
        await _recordLoginAttempt(identifier: trimmedEmail, success: false);
      } catch (_) {}
      throw const AuthFailure(
        AuthFailureKind.staffRowMissing,
        'Akun email kamu sudah masuk, tetapi data pemilik belum ada. Isi form buat akun pemilik dengan email dan kata sandi yang sama untuk memulihkannya.',
      );
    }
    // Supabase Auth just proved this password is current, so a
    // stale local hash must not block the sign-in. This happens
    // after a password reset through the recovery page on the
    // owner's domain, which changes the Supabase password only.
    // The stored hash is synced to the proven password; lockout
    // and active checks in _checkCredential still apply.
    final provenHash = hashCredentialHex(password, trimmedEmail.toLowerCase());
    if (local['password_hash'] != provenHash) {
      try {
        await _store.update('staff_users', local['id'] as String, {
          'password_hash': provenHash,
        });
      } catch (_) {}
      local = {...local, 'password_hash': provenHash};
    }
    return _checkCredential(local, provenHash, 'password_hash', trimmedEmail);
  }

  /// Sends another signup confirmation email. Only offered when
  /// a sign-in or sign-up actually reported an unconfirmed email.
  Future<void> resendConfirmationEmail(String email) async {
    final trimmedEmail = email.trim();
    final client = SupabaseConfig.client;
    if (client == null) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Terjadi kesalahan. Coba lagi nanti.',
      );
    }
    try {
      await client.auth.resend(email: trimmedEmail, type: OtpType.signup);
    } catch (e) {
      final kind = classifyAuthFailure(e.toString());
      throw AuthFailure(kind, authFailureMessage(kind));
    }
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
    // Change the Supabase Auth password first, while the session
    // that proved the old password is active. Changing only the
    // local hash would leave the two out of step and the next
    // email sign-in would fail. When there is no live session,
    // keep the previous local-only behavior.
    final client = SupabaseConfig.client;
    final sessionUser = client?.auth.currentUser;
    if (client != null &&
        sessionUser != null &&
        sessionUser.email?.toLowerCase() == email.trim().toLowerCase()) {
      try {
        await client.auth.updateUser(UserAttributes(password: newPassword));
      } catch (_) {
        throw Exception(
          'Kata sandi belum bisa diubah. Periksa koneksi internet, lalu coba lagi.',
        );
      }
    }
    await _store.update('staff_users', staffId, {
      'password_hash': hashCredentialHex(
        newPassword,
        email.trim().toLowerCase(),
      ),
    });
    // Keep the Firebase mirror in step. A failure here never
    // blocks the change: the login-time recovery heals the
    // mirror the next time the user resets through Firebase.
    try {
      await FirebaseAuthService().syncPasswordChange(
        email,
        currentPassword,
        newPassword,
      );
    } catch (_) {}
  }

  Future<void> sendPasswordReset(String email) async {
    // Firebase owns reset emails when it initialized: the link
    // opens the handler page on the owner's domain, which applies
    // the reset and syncs the new password back to Supabase. When
    // Firebase is not initialized, the Supabase reset page is used.
    if (FirebaseConfig.initialized) {
      await FirebaseAuthService().sendPasswordReset(email.trim());
      return;
    }
    final client = SupabaseConfig.client;
    if (client == null) {
      throw Exception(
        'Pemulihan kata sandi butuh koneksi akun online. Hubungi pemilik usaha untuk mengatur ulang kata sandi.',
      );
    }
    try {
      // The link in the email opens the reset page on the owner's
      // own domain, where the new password is set. That page must
      // be allowlisted in the Supabase dashboard under
      // Authentication, URL Configuration, Redirect URLs.
      await client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: passwordResetRedirectUrl,
      );
    } catch (_) {
      throw Exception('Gagal mengirim email pemulihan. Coba lagi nanti.');
    }
  }

  /// After Firebase verified the email address, copies that
  /// confirmation to the Supabase account so sign-in stops being
  /// blocked. Returns true when the account is confirmed.
  Future<bool> verifyEmailViaFirebase(String email, String password) async {
    if (!FirebaseConfig.initialized) return false;
    try {
      return await FirebaseAuthService().confirmEmail(email.trim(), password);
    } on AuthBridgeUnavailable {
      rethrow;
    } catch (_) {
      return false;
    }
  }

  /// After the user reset the password through Firebase, copies
  /// the new password to the Supabase account. Returns true when
  /// the passwords match again.
  Future<bool> recoverPasswordViaFirebase(String email, String password) async {
    if (!FirebaseConfig.initialized) return false;
    try {
      return await FirebaseAuthService().recoverAfterReset(
        email.trim(),
        password,
      );
    } on AuthBridgeUnavailable {
      rethrow;
    } catch (_) {
      return false;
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
