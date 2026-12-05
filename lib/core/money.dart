// Money is always stored as an integer in the smallest unit.
// USD/EUR: cents. IDR/JPY: whole rupiah/yen (zero-decimal currencies).
// No floating point is used for totals, so rounding is explicit.

/// Currencies the user can pick, with their display symbols.
/// Changing currency only changes how amounts are displayed; amounts are
/// stored in the currency's minor unit, so the currency should be set
/// before menu prices are entered.
const Map<String, String> currencySymbols = {
  'USD': '\$',
  'IDR': 'Rp',
  'EUR': '€',
  'JPY': '¥',
  'MYR': 'RM',
  'SGD': 'S\$',
  'GBP': '£',
  'AUD': 'A\$',
  'PHP': '₱',
  'THB': '฿',
  'VND': '₫',
  'INR': '₹',
  'KRW': '₩',
  'CNY': '¥',
};

bool isZeroDecimal(String code) =>
    const {'IDR', 'JPY', 'KRW', 'VND'}.contains(code.toUpperCase());

String formatMoney(int minor, String code, String symbol) =>
    formatMoneyWithStyle(minor, code, symbol, 'en');

/// Amount formatting that follows the number-format setting from
/// Settings: 'id' groups thousands with dots and uses a comma for
/// decimals (1.000,50), 'en' groups with commas and uses a dot
/// (1,000.50). Receipts use this; the rest of the app keeps the
/// plain [formatMoney] form.
String formatMoneyWithStyle(
  int minor,
  String code,
  String symbol,
  String numberFormat,
) {
  final negative = minor < 0;
  final abs = minor.abs();
  final thousandsSep = numberFormat == 'id' ? '.' : ',';
  final decimalSep = numberFormat == 'id' ? ',' : '.';
  final sign = negative ? '-' : '';
  if (isZeroDecimal(code)) {
    return '$sign$symbol${_grouped(abs, thousandsSep)}';
  }
  final whole = abs ~/ 100;
  final cents = abs % 100;
  return '$sign$symbol${_grouped(whole, thousandsSep)}$decimalSep${cents.toString().padLeft(2, '0')}';
}

String _grouped(int n, String sep) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(sep);
    out.write(s[i]);
  }
  return out.toString();
}

/// Returns (subtotal, tax, total) in minor units.
({int subtotal, int tax, int total}) calcTotals({
  required List<({int price, int qty, int discount})> lines,
  required int taxPercent,
  required bool taxInclusive,
}) {
  var subtotal = 0;
  for (final l in lines) {
    subtotal += (l.price * l.qty) - l.discount;
  }
  if (subtotal < 0) subtotal = 0;
  if (taxInclusive) {
    // Tax is already inside the price: extract it for display only.
    final tax = (subtotal * taxPercent) ~/ (100 + taxPercent);
    return (subtotal: subtotal, tax: tax, total: subtotal);
  }
  final tax = (subtotal * taxPercent + 50) ~/ 100;
  return (subtotal: subtotal, tax: tax, total: subtotal + tax);
}

int calcChange({required int paid, required int total}) =>
    paid > total ? paid - total : 0;

/// Parses a user-typed amount in Indonesian style ("12.000", "12.000,50",
/// "12,5") or US style ("12,000.50", "12.5"). Returns 0 when the text is
/// not a number.
double parseAmountInput(String s) {
  var t = s.trim().replaceAll(RegExp(r'\s'), '');
  if (t.isEmpty) return 0;
  final negative = t.startsWith('-');
  if (negative) t = t.substring(1);
  final lastDot = t.lastIndexOf('.');
  final lastComma = t.lastIndexOf(',');
  String out;
  if (lastDot >= 0 && lastComma >= 0) {
    out = lastDot > lastComma
        ? t.replaceAll(',', '') // 12,000.50
        : t.replaceAll('.', '').replaceAll(',', '.'); // 12.000,50
  } else if (lastComma >= 0) {
    out = t.replaceAll(',', '.'); // 12,5 -> 12.5
  } else if (lastDot >= 0) {
    // Only dots: "12.000" is twelve thousand, "12.5" is twelve point five.
    final after = t.substring(lastDot + 1);
    final isThousands =
        after.length == 3 &&
        RegExp(r'^\d+$').hasMatch(after) &&
        RegExp(r'^\d+(\.\d{3})*$').hasMatch(t);
    out = isThousands ? t.replaceAll('.', '') : t;
  } else {
    out = t;
  }
  final v = double.tryParse(out) ?? 0;
  return negative ? -v : v;
}

/// Parses a whole-number input, tolerating thousand separators
/// ("1.000" -> 1000).
int parseIntInput(String s) {
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(digits) ?? 0;
}

/// Order display numbers: PREFIX-20261029-0001 style, date +
/// sequence. The prefix comes from the receipt_prefix setting in
/// Settings and defaults to RAN, so a changed prefix applies to
/// every new sale number.
String orderDisplayNumber(DateTime now, int sequence, [String prefix = 'RAN']) {
  final d =
      '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  return '$prefix-$d-${sequence.toString().padLeft(4, '0')}';
}
