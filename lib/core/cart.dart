// Sale totals for the POS cart. All money is integer minor units.
// A line discount is capped at the line gross so a total can never go
// negative. A transaction discount is applied after line discounts,
// then service charge, then tax on the discounted subtotal.
class CartLine {
  final String itemId;
  final String name;
  final int unitPriceMinor;
  final int costMinor;
  final int qty;
  final int lineDiscountMinor;
  const CartLine({
    required this.itemId,
    required this.name,
    required this.unitPriceMinor,
    this.costMinor = 0,
    required this.qty,
    this.lineDiscountMinor = 0,
  });
  int get gross => unitPriceMinor * qty;
  int get discount => lineDiscountMinor < 0
      ? 0
      : (lineDiscountMinor > gross ? gross : lineDiscountMinor);
  int get net => gross - discount;
  CartLine copyWith({int? qty, int? lineDiscountMinor, int? unitPriceMinor}) =>
      CartLine(
        itemId: itemId,
        name: name,
        unitPriceMinor: unitPriceMinor ?? this.unitPriceMinor,
        costMinor: costMinor,
        qty: qty ?? this.qty,
        lineDiscountMinor: lineDiscountMinor ?? this.lineDiscountMinor,
      );
}

class SaleTotals {
  final int subtotal;
  final int lineDiscount;
  final int transactionDiscount;
  final int extraDiscount;
  final int service;
  final int tax;
  final int total;
  final int cogs;
  const SaleTotals({
    required this.subtotal,
    required this.lineDiscount,
    required this.transactionDiscount,
    this.extraDiscount = 0,
    required this.service,
    required this.tax,
    required this.total,
    required this.cogs,
  });
}

int _percentOf(int amount, int percent) {
  if (percent <= 0 || amount <= 0) return 0;
  return (amount * percent + 50) ~/ 100;
}

int roundToNearest(int amount, int step) {
  if (step <= 1) return amount;
  final rem = amount % step;
  if (rem == 0) return amount;
  return rem * 2 >= step ? amount + (step - rem) : amount - rem;
}

/// Quantity tiers stored as JSON: [{"min_qty":5,"price_minor":9000}].
/// The best tier whose minimum quantity is met wins. Returns the
/// base price when no tier applies.
int effectiveUnitPrice({
  required int basePriceMinor,
  required int qty,
  String? qtyPriceJson,
  int? customerGroupPriceMinor,
}) {
  if (customerGroupPriceMinor != null && customerGroupPriceMinor > 0) {
    return customerGroupPriceMinor;
  }
  if (qtyPriceJson == null || qtyPriceJson.isEmpty) return basePriceMinor;
  try {
    final tiers = _decodeTiers(qtyPriceJson);
    var best = basePriceMinor;
    var bestMin = 0;
    for (final t in tiers) {
      if (qty >= t.$1 && t.$1 >= bestMin && t.$2 > 0) {
        best = t.$2;
        bestMin = t.$1;
      }
    }
    return best;
  } catch (_) {
    return basePriceMinor;
  }
}

List<(int, int)> _decodeTiers(String json) {
  final out = <(int, int)>[];
  final minRe = RegExp(r'"min_qty"\s*:\s*(\d+)');
  final priceRe = RegExp(r'"price_minor"\s*:\s*(\d+)');
  // Split on objects without a JSON dependency in this pure file.
  for (final part in json.split('{')) {
    final min = minRe.firstMatch(part);
    final price = priceRe.firstMatch(part);
    if (min != null && price != null) {
      out.add((int.parse(min.group(1)!), int.parse(price.group(1)!)));
    }
  }
  return out;
}

String encodeQtyTier(int minQty, int priceMinor) =>
    '[{"min_qty":$minQty,"price_minor":$priceMinor}]';

SaleTotals calcSaleTotals({
  required List<CartLine> lines,
  int transactionDiscountPercent = 0,
  int transactionDiscountMinor = 0,
  int extraDiscountMinor = 0,
  int taxPercent = 10,
  bool taxInclusive = false,
  int servicePercent = 0,
  int roundingStep = 1,
}) {
  var gross = 0;
  var lineDiscount = 0;
  var cogs = 0;
  for (final line in lines) {
    gross += line.gross;
    lineDiscount += line.discount;
    cogs += line.costMinor * line.qty;
  }
  var afterLines = gross - lineDiscount;
  if (afterLines < 0) afterLines = 0;
  var txDiscount = transactionDiscountMinor;
  if (transactionDiscountPercent > 0) {
    txDiscount = _percentOf(afterLines, transactionDiscountPercent);
  }
  if (txDiscount > afterLines) txDiscount = afterLines;
  var extra = extraDiscountMinor;
  final afterTx = afterLines - txDiscount;
  if (extra > afterTx) extra = afterTx;
  if (extra < 0) extra = 0;
  final discounted = afterTx - extra;
  final service = _percentOf(discounted, servicePercent);
  final taxable = discounted + service;
  int tax;
  int total;
  if (taxInclusive) {
    tax = taxPercent <= 0 ? 0 : (taxable * taxPercent) ~/ (100 + taxPercent);
    total = taxable;
  } else {
    tax = _percentOf(taxable, taxPercent);
    total = taxable + tax;
  }
  total = roundToNearest(total, roundingStep);
  return SaleTotals(
    subtotal: gross,
    lineDiscount: lineDiscount,
    transactionDiscount: txDiscount,
    extraDiscount: extra,
    service: service,
    tax: tax,
    total: total,
    cogs: cogs,
  );
}

int discountFromPercent(int amount, int percent) => _percentOf(amount, percent);

/// Change due for a cash payment. Never negative: underpayment is
/// handled by partial payment, not by negative change.
int calcChangeDue({required int paid, required int total}) =>
    paid > total ? paid - total : 0;

int remainingDue({required int total, required int paid}) =>
    total > paid ? total - paid : 0;

/// Validates a split payment: every part must be positive and the
/// parts must add up to at least the total for a full settlement,
/// or any positive sum for a partial settlement.
bool isValidSplit(List<int> parts, int total, {bool allowPartial = true}) {
  if (parts.isEmpty) return false;
  if (parts.any((p) => p <= 0)) return false;
  final sum = parts.fold(0, (a, b) => a + b);
  if (!allowPartial && sum < total) return false;
  return sum > 0;
}

/// Validates the parts of a payment dialog before checkout.
/// Returns null when the parts may be saved, otherwise a plain
/// message telling the cashier what to fix. Overpayment is
/// never allowed. A shortfall is allowed only when the rest is
/// recorded as a debt, which needs a customer.
String? paymentPartsError({
  required int total,
  required List<int> parts,
  required bool hasCustomer,
  required bool payRemainderAsDebt,
}) {
  if (parts.isEmpty) return 'Tambahkan dulu metode pembayaran.';
  if (parts.any((p) => p <= 0)) {
    return 'Setiap bagian harus lebih dari nol.';
  }
  final paid = parts.fold(0, (a, b) => a + b);
  if (paid > total) return 'Jumlah pembayaran melebihi total.';
  if (paid < total) {
    if (!hasCustomer) {
      return 'Sisa pembayaran belum lunas. Pilih pelanggan di kasir untuk hutang, atau lengkapi pembayarannya.';
    }
    if (!payRemainderAsDebt) {
      return 'Sisa pembayaran belum lunas. Centang hutang untuk sisanya, atau lengkapi pembayarannya.';
    }
  }
  return null;
}
