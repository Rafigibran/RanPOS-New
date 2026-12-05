// Pure PIN credential logic. No database or framework
// dependency, so it can be unit tested directly. The app has no
// login: a PIN is only asked when an Owner or Manager must
// approve a discount, a cancellation, or a return. PIN values
// are never stored as plain text: the service layer stores only
// the hash produced here.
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

bool isValidPin(String pin) =>
    pin.length >= 4 && pin.length <= 6 && RegExp(r'^[0-9]+$').hasMatch(pin);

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
