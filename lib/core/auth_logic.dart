// Pure login, lockout and credential logic. No database or
// framework dependency, so it can be unit tested directly.
// PIN and password values are never stored as plain text: the
// service layer stores only the hash produced here.
int hashCredential(String value, String salt) {
  var hash = 5381;
  final input = '$salt::$value';
  for (var round = 0; round < 200; round++) {
    for (var i = 0; i < input.length; i++) {
      hash = ((hash << 5) + hash + input.codeUnitAt(i) + round) & 0x7fffffff;
    }
  }
  return hash;
}

String hashCredentialHex(String value, String salt) =>
    hashCredential(value, salt).toRadixString(16).padLeft(8, '0');

const int maxFailedAttempts = 5;
const Duration lockoutDuration = Duration(minutes: 5);

bool isLockedOut(int failedAttempts, DateTime? lockedUntil, DateTime now) {
  if (failedAttempts < maxFailedAttempts) return false;
  if (lockedUntil == null) return false;
  return now.isBefore(lockedUntil);
}

Duration lockoutRemaining(DateTime? lockedUntil, DateTime now) {
  if (lockedUntil == null) return Duration.zero;
  final left = lockedUntil.difference(now);
  return left.isNegative ? Duration.zero : left;
}

String lockoutMessage(DateTime? lockedUntil, DateTime now) {
  final left = lockoutRemaining(lockedUntil, now);
  final minutes = left.inMinutes;
  final seconds = left.inSeconds % 60;
  if (minutes > 0) {
    return 'Akun terkunci. Coba lagi dalam $minutes menit.';
  }
  return 'Akun terkunci. Coba lagi dalam $seconds detik.';
}

bool isValidPin(String pin) =>
    pin.length >= 4 && pin.length <= 6 && RegExp(r'^[0-9]+$').hasMatch(pin);

bool isValidPassword(String password) => password.length >= 6;

/// Why an email/password sign-in or sign-up failed, in terms a
/// shop user can act on. Classification works on the raw error
/// text only, so it can be unit tested without a live account
/// service. The raw text is never shown to the user.
enum AuthFailureKind {
  alreadyRegistered,
  invalidCredentials,
  emailNotConfirmed,
  staffRowMissing,
  network,
  unknown,
}

AuthFailureKind classifyAuthFailure(String rawError) {
  final text = rawError.toLowerCase();
  if (text.contains('user_already_exists') ||
      text.contains('user already registered') ||
      text.contains('already registered') ||
      text.contains('user already exists')) {
    return AuthFailureKind.alreadyRegistered;
  }
  if (text.contains('email_not_confirmed') ||
      text.contains('email not confirmed') ||
      text.contains('email not verified') ||
      text.contains('confirmation')) {
    return AuthFailureKind.emailNotConfirmed;
  }
  if (text.contains('invalid_credentials') ||
      text.contains('invalid login credentials') ||
      text.contains('invalid email or password')) {
    return AuthFailureKind.invalidCredentials;
  }
  if (text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('network is unreachable') ||
      text.contains('connection refused') ||
      text.contains('timed out') ||
      text.contains('clientexception')) {
    return AuthFailureKind.network;
  }
  return AuthFailureKind.unknown;
}

/// The plain Indonesian sentence shown for each failure kind.
/// Never mentions a service name or a technical term, and never
/// tells the owner of an existing account to try another email.
String authFailureMessage(AuthFailureKind kind) {
  switch (kind) {
    case AuthFailureKind.alreadyRegistered:
      return 'Email ini sudah terdaftar. Masuk dengan email dan kata sandi yang sama.';
    case AuthFailureKind.invalidCredentials:
      return 'Email atau kata sandi salah.';
    case AuthFailureKind.emailNotConfirmed:
      return 'Email belum dikonfirmasi. Periksa kotak masuk email kamu, lalu coba masuk lagi.';
    case AuthFailureKind.staffRowMissing:
      return 'Akun email kamu sudah masuk, tetapi data pemilik belum ada. Isi form buat akun pemilik dengan email dan kata sandi yang sama untuk memulihkannya.';
    case AuthFailureKind.network:
      return 'Periksa koneksi internet, lalu coba lagi.';
    case AuthFailureKind.unknown:
      return 'Terjadi kesalahan. Coba lagi nanti.';
  }
}

/// A typed login failure. The UI reads [kind] to decide what to
/// offer next (for example, resending a confirmation email), and
/// shows only [message].
class AuthFailure implements Exception {
  final AuthFailureKind kind;
  final String message;
  final bool canResendConfirmation;
  const AuthFailure(
    this.kind,
    this.message, {
    this.canResendConfirmation = false,
  });
  @override
  String toString() => message;
}

/// What to do when sign-up reports that the email is already
/// registered and a sign-in with the same email and password
/// has been attempted.
enum OwnerRecoveryOutcome { enterApp, createStaffRow, wrongPassword }

OwnerRecoveryOutcome resolveAlreadyRegistered({
  required bool signInSucceeded,
  required bool staffRowExists,
}) {
  if (!signInSucceeded) return OwnerRecoveryOutcome.wrongPassword;
  if (staffRowExists) return OwnerRecoveryOutcome.enterApp;
  return OwnerRecoveryOutcome.createStaffRow;
}

/// A discount needs Owner or Manager approval when it is large:
/// more than 20 percent, or more than Rp 50.000 in minor units
/// for the active currency. Small discounts by a cashier are fine.
bool discountNeedsApproval({
  required int percent,
  required int nominalMinor,
  required int subtotalMinor,
}) {
  if (percent > 20) return true;
  if (subtotalMinor > 0 && nominalMinor * 100 > subtotalMinor * 20) {
    return true;
  }
  if (nominalMinor > 50000 && subtotalMinor <= 0) return true;
  return false;
}
