// Subscription plan limits. FREE limits are the ones the owner
// confirmed: 50 products and 100 transactions per month, 1 outlet,
// 1 account. Prices and limits for paid plans follow POS.txt, with
// the FREE numbers replaced by the confirmed ones. No ads are used.
enum PlanId { free, starter, business }

class PlanLimits {
  final PlanId id;
  final String name;
  final int priceMinor;
  final int maxOutlets;
  final int maxAccounts;
  final int? maxProducts;
  final int? maxTransactionsPerMonth;
  final bool bluetoothPrinting;
  final bool multiOutlet;
  final bool advancedAnalytics;
  const PlanLimits({
    required this.id,
    required this.name,
    required this.priceMinor,
    required this.maxOutlets,
    required this.maxAccounts,
    required this.maxProducts,
    required this.maxTransactionsPerMonth,
    required this.bluetoothPrinting,
    required this.multiOutlet,
    required this.advancedAnalytics,
  });
}

const Map<PlanId, PlanLimits> planLimits = {
  PlanId.free: PlanLimits(
    id: PlanId.free,
    name: 'FREE',
    priceMinor: 0,
    maxOutlets: 1,
    maxAccounts: 1,
    maxProducts: 50,
    maxTransactionsPerMonth: 100,
    bluetoothPrinting: false,
    multiOutlet: false,
    advancedAnalytics: false,
  ),
  PlanId.starter: PlanLimits(
    id: PlanId.starter,
    name: 'STARTER',
    priceMinor: 49000,
    maxOutlets: 1,
    maxAccounts: 2,
    maxProducts: 1000,
    maxTransactionsPerMonth: null,
    bluetoothPrinting: true,
    multiOutlet: false,
    advancedAnalytics: false,
  ),
  PlanId.business: PlanLimits(
    id: PlanId.business,
    name: 'BUSINESS',
    priceMinor: 199000,
    maxOutlets: 3,
    maxAccounts: 15,
    maxProducts: 15000,
    maxTransactionsPerMonth: null,
    bluetoothPrinting: true,
    multiOutlet: true,
    advancedAnalytics: true,
  ),
};

PlanId planFromName(String? name) {
  switch (name?.toLowerCase()) {
    case 'starter':
      return PlanId.starter;
    case 'business':
      return PlanId.business;
    default:
      return PlanId.free;
  }
}

String planName(PlanId id) => planLimits[id]!.name;

extension PlanTier on PlanLimits {
  /// True when this plan is at least [other] in the
  /// FREE, STARTER, BUSINESS order.
  bool atLeast(PlanId other) =>
      PlanId.values.indexOf(id) >= PlanId.values.indexOf(other);
}

/// Thrown when a plan limit blocks an action. The UI shows [message]
/// together with an upgrade prompt, it never silently drops the action.
class PlanLimitException implements Exception {
  final String message;
  PlanLimitException(this.message);
  @override
  String toString() => message;
}

bool canAddProduct(PlanLimits plan, int activeProductCount) {
  final max = plan.maxProducts;
  if (max == null) return true;
  return activeProductCount < max;
}

void checkAddProduct(PlanLimits plan, int activeProductCount) {
  if (!canAddProduct(plan, activeProductCount)) {
    throw PlanLimitException(
      'Batas paket ${plan.name} tercapai: maksimal ${plan.maxProducts} produk. Upgrade paket untuk menambah produk.',
    );
  }
}

bool canCreateSale(PlanLimits plan, int salesThisMonth) {
  final max = plan.maxTransactionsPerMonth;
  if (max == null) return true;
  return salesThisMonth < max;
}

void checkCreateSale(PlanLimits plan, int salesThisMonth) {
  if (!canCreateSale(plan, salesThisMonth)) {
    throw PlanLimitException(
      'Batas paket ${plan.name} tercapai: maksimal ${plan.maxTransactionsPerMonth} transaksi per bulan. Upgrade paket untuk melanjutkan penjualan.',
    );
  }
}

bool canAddOutlet(PlanLimits plan, int outletCount) =>
    outletCount < plan.maxOutlets;

bool canAddAccount(PlanLimits plan, int accountCount) =>
    accountCount < plan.maxAccounts;
