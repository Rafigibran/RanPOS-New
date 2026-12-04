// Roles and permissions, POS.txt section 11. Owner can do
// everything. Manager can do everything except manage staff and
// change plan settings. Cashier cannot see cost prices or finance
// reports and needs approval for discounts, returns and voids.
// Stock keeper manages stock and purchases, not sales or finance.
enum StaffRole { owner, manager, cashier, stockKeeper }

StaffRole roleFromName(String? name) {
  switch (name?.toLowerCase()) {
    case 'manager':
      return StaffRole.manager;
    case 'cashier':
    case 'kasir':
      return StaffRole.cashier;
    case 'stock_keeper':
    case 'stockkeeper':
    case 'staf inventaris':
    case 'staf_inventaris':
      return StaffRole.stockKeeper;
    default:
      return StaffRole.owner;
  }
}

String roleLabel(StaffRole role) {
  switch (role) {
    case StaffRole.owner:
      return 'Owner';
    case StaffRole.manager:
      return 'Manager';
    case StaffRole.cashier:
      return 'Kasir';
    case StaffRole.stockKeeper:
      return 'Staf Inventaris';
  }
}

class Permissions {
  static bool canViewCost(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canViewFinance(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canManageStaff(StaffRole role) => role == StaffRole.owner;
  static bool canManageSettings(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canEditPrice(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canApproveDiscount(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canApproveReturn(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canVoidSale(StaffRole role) =>
      role == StaffRole.owner || role == StaffRole.manager;
  static bool canOpenCloseShift(StaffRole role) => true;
  static bool canManageStock(StaffRole role) => role != StaffRole.cashier;
  static bool canSell(StaffRole role) =>
      role == StaffRole.owner ||
      role == StaffRole.manager ||
      role == StaffRole.cashier;
}
