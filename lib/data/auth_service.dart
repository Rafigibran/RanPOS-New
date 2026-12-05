import '../core/auth_logic.dart';
import '../core/permissions.dart';
import 'store.dart';

/// PIN approvals against the local staff table only. The app has
/// no login, no email, and no password: a PIN is only asked when
/// an Owner or Manager must approve a discount, a cancellation,
/// or a return. No PIN is ever stored as plain text, only the
/// salted hash. When no Owner or Manager has a PIN set at all,
/// there is nothing to check against, so approvals pass and the
/// actor is recorded as the owner: setting a PIN in the staff
/// screen is what turns approval protection on.
class AuthService {
  final DataStore _store;

  AuthService({DataStore? store}) : _store = store ?? createStore();

  Future<List<Map<String, dynamic>>> _staff() async =>
      _store.list('staff_users', orderBy: 'name');

  /// True when at least one active Owner or Manager has a PIN.
  Future<bool> hasApproverPin() async {
    for (final s in await _staff()) {
      if (!Permissions.canApproveDiscount(roleFromName(s['role'] as String?))) {
        continue;
      }
      if (intVal(s['is_active']) != 1) continue;
      final hash = s['pin_hash'] as String?;
      if (hash != null && hash.isNotEmpty) return true;
    }
    return false;
  }

  /// Verify an Owner or Manager PIN for approvals. Returns the
  /// approver name, or null when the PIN does not belong to an
  /// approver. Inactive accounts never approve.
  Future<String?> verifyApproverPin(String pin) async {
    final staff = await _staff();
    for (final s in staff) {
      final role = roleFromName(s['role'] as String?);
      if (!Permissions.canApproveDiscount(role)) continue;
      if (intVal(s['is_active']) != 1) continue;
      final hash = s['pin_hash'] as String?;
      if (hash == null || hash.isEmpty) continue;
      if (hashCredentialHex(pin.trim(), s['id'] as String) == hash) {
        return s['name'] as String;
      }
    }
    return null;
  }
}
