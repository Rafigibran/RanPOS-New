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

/// A typed login failure carrying only a plain Indonesian message.
/// There is no server account behind the login anymore: every
/// failure is decided from the local staff table.
class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);
  @override
  String toString() => message;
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
