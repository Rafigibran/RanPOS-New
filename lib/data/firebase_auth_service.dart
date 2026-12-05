import 'package:firebase_auth/firebase_auth.dart';

import '../core/env_config.dart';
import 'auth_bridge_service.dart';
import 'firebase_config.dart';

/// Firebase Auth is used only for password reset and email
/// verification emails. It never signs the user into the app:
/// sign-in, sessions, and database access stay on Supabase Auth.
/// A Firebase account mirrors the Supabase account (same email
/// and password) so the Firebase emails act on the right person,
/// and the firebase-auth-sync Edge Function copies the result
/// back to the Supabase account. Every method here is a no-op
/// that reports failure when Firebase is not configured, so the
/// Supabase-only flows keep working before setup is done.
class FirebaseAuthService {
  FirebaseAuthService({FirebaseAuth? auth, AuthBridgeService? syncService})
    : _authOverride = auth,
      _syncService = syncService ?? AuthBridgeService();

  final FirebaseAuth? _authOverride;
  final AuthBridgeService _syncService;

  FirebaseAuth? get _auth {
    if (_authOverride != null) return _authOverride;
    return FirebaseConfig.auth;
  }

  ActionCodeSettings get _settings =>
      ActionCodeSettings(url: firebaseActionUrl, handleCodeInApp: false);

  /// Makes sure a Firebase account exists for this email with the
  /// same password, and sends a verification email when the
  /// address is not verified yet. Best effort: any failure is
  /// swallowed because the Supabase account already works and
  /// the login-time recovery below heals a missing mirror.
  Future<bool> ensureMirrorUser(String email, String password) async {
    final auth = _auth;
    if (auth == null) return false;
    try {
      final trimmed = email.trim();
      UserCredential cred;
      try {
        cred = await auth.signInWithEmailAndPassword(
          email: trimmed,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code != 'user-not-found' && e.code != 'invalid-credential') {
          return false;
        }
        // Unknown email, or an older project that still reports
        // user-not-found: create the mirror account.
        try {
          cred = await auth.createUserWithEmailAndPassword(
            email: trimmed,
            password: password,
          );
        } catch (_) {
          return false;
        }
      }
      final user = cred.user;
      if (user == null) return false;
      try {
        await user.reload();
        final fresh = auth.currentUser;
        if (fresh != null && !(fresh.emailVerified)) {
          await fresh.sendEmailVerification(_settings);
        }
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sends the Firebase password reset email. The link opens the
  /// handler page on the owner's domain, which applies the reset
  /// and syncs the new password back to Supabase.
  Future<void> sendPasswordReset(String email) async {
    final auth = _auth;
    if (auth == null) {
      throw Exception('Gagal mengirim email pemulihan. Coba lagi nanti.');
    }
    try {
      await auth.sendPasswordResetEmail(
        email: email.trim(),
        actionCodeSettings: _settings,
      );
    } catch (_) {
      throw Exception(
        'Gagal mengirim email pemulihan. Periksa email dan koneksi, lalu coba lagi.',
      );
    }
  }

  /// Sends another Firebase verification email. Used when the
  /// sign-in is blocked on an unconfirmed email.
  Future<void> sendVerificationEmail(String email, String password) async {
    final auth = _auth;
    if (auth == null) {
      throw Exception('Gagal mengirim email verifikasi. Coba lagi nanti.');
    }
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw Exception('Gagal mengirim email verifikasi. Coba lagi nanti.');
      }
      await user.reload();
      final fresh = auth.currentUser;
      if (fresh != null && !fresh.emailVerified) {
        await fresh.sendEmailVerification(_settings);
      }
    } catch (e) {
      if (e is Exception && e.toString().contains('Gagal mengirim')) rethrow;
      throw Exception(
        'Gagal mengirim email verifikasi. Periksa email dan kata sandi, lalu coba lagi.',
      );
    }
  }

  /// After the user reset the password through Firebase (on any
  /// page), proves the new password to Firebase and copies it to
  /// the Supabase account through the sync function. Returns
  /// true only when the Supabase password now matches.
  Future<bool> recoverAfterReset(String email, String password) async {
    final auth = _auth;
    if (auth == null) return false;
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) return false;
      final token = await user.getIdToken();
      if (token == null) return false;
      final synced = await _syncService.syncPassword(token, password);
      return synced;
    } on AuthBridgeUnavailable {
      rethrow;
    } catch (_) {
      return false;
    } finally {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }

  /// Checks whether Firebase already verified this email, and if
  /// so copies that confirmation to the Supabase account.
  /// Returns true only when the Supabase account is confirmed.
  Future<bool> confirmEmail(String email, String password) async {
    final auth = _auth;
    if (auth == null) return false;
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) return false;
      await user.reload();
      final fresh = auth.currentUser;
      if (fresh == null || !fresh.emailVerified) return false;
      final token = await fresh.getIdToken();
      if (token == null) return false;
      return await _syncService.confirmEmail(token);
    } on AuthBridgeUnavailable {
      rethrow;
    } catch (_) {
      return false;
    } finally {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }

  /// Updates the Firebase password after an in-app password
  /// change, keeping the mirror in step. Best effort: a failure
  /// is reported as false and the login-time recovery heals it
  /// the next time the user resets through Firebase.
  Future<bool> syncPasswordChange(
    String email,
    String currentPassword,
    String newPassword,
  ) async {
    final auth = _auth;
    if (auth == null) return false;
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: currentPassword,
      );
      final user = cred.user;
      if (user == null) return false;
      await user.updatePassword(newPassword);
      return true;
    } catch (_) {
      return false;
    }
  }
}
