import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/l10n.dart';
import 'package:ranpos/core/money.dart';
import 'package:ranpos/core/receipt.dart';

void main() {
  test('tax exclusive totals', () {
    final t = calcTotals(
      lines: [(price: 1699, qty: 1, discount: 0)],
      taxPercent: 5,
      taxInclusive: false,
    );
    expect(t.subtotal, 1699);
    expect(t.tax, 85);
    expect(t.total, 1784);
  });

  test('tax inclusive extracts tax without changing total', () {
    final t = calcTotals(
      lines: [(price: 1050, qty: 1, discount: 0)],
      taxPercent: 5,
      taxInclusive: true,
    );
    expect(t.total, 1050);
    expect(t.tax, 50);
  });

  test('money formatting USD and IDR', () {
    expect(formatMoney(1699, 'USD', '\$'), '\$16.99');
    expect(formatMoney(17000, 'IDR', 'Rp'), 'Rp17,000');
  });

  test('number-format setting styles receipt amounts', () {
    expect(formatMoneyWithStyle(17000, 'IDR', 'Rp', 'id'), 'Rp17.000');
    expect(formatMoneyWithStyle(17000, 'IDR', 'Rp', 'en'), 'Rp17,000');
    expect(formatMoneyWithStyle(1699, 'USD', '\$', 'id'), '\$16,99');
    expect(formatMoneyWithStyle(1699, 'USD', '\$', 'en'), '\$16.99');
  });

  test('receipt date follows the date-format setting', () {
    final dt = DateTime(2026, 12, 31, 21, 41);
    expect(formatReceiptDate(dt, 'dd/mm/yyyy'), '31/12/2026 21:41');
    expect(formatReceiptDate(dt, 'mm/dd/yyyy'), '12/31/2026 21:41');
    expect(formatReceiptDate(dt, 'yyyy-mm-dd'), '2026-12-31 21:41');
    expect(formatReceiptDate(dt, 'bogus'), '31/12/2026 21:41');
  });

  test('change is never negative', () {
    expect(calcChange(paid: 1000, total: 1500), 0);
    expect(calcChange(paid: 2000, total: 1500), 500);
  });

  test('order display number format', () {
    expect(orderDisplayNumber(DateTime(2026, 10, 29), 3), 'RAN-20261029-0003');
    expect(
      orderDisplayNumber(DateTime(2026, 10, 29), 3, 'TOKO'),
      'TOKO-20261029-0003',
    );
  });

  test('locale mapping and fallback', () {
    expect(L.resolve('id-ID', 'system'), 'id');
    expect(L.resolve('ar-SA', 'system'), 'ar');
    expect(L.resolve('fr-FR', 'system'), 'en');
    expect(L.resolve('en-US', 'es'), 'es');
    expect(L.t('id', 'home'), 'Beranda');
    expect(L.t('ar', 'home'), 'الرئيسية');
  });

  test('parseAmountInput handles Indonesian and US styles', () {
    expect(parseAmountInput('12.000'), 12000);
    expect(parseAmountInput('1.250.000'), 1250000);
    expect(parseAmountInput('12.000,50'), 12000.5);
    expect(parseAmountInput('12,5'), 12.5);
    expect(parseAmountInput('12,000.50'), 12000.5);
    expect(parseAmountInput('12.5'), 12.5);
    expect(parseAmountInput('12000'), 12000);
    expect(parseAmountInput(' 12.000 '), 12000);
    expect(parseAmountInput(''), 0);
    expect(parseAmountInput('abc'), 0);
  });

  test('parseIntInput strips thousand separators', () {
    expect(parseIntInput('1.000'), 1000);
    expect(parseIntInput('4'), 4);
    expect(parseIntInput(''), 0);
  });

  test('invalidAmount key exists in all languages', () {
    for (final lang in ['id', 'en', 'ja', 'zh', 'es', 'ar']) {
      expect(L.t(lang, 'invalidAmount'), isNot('invalidAmount'));
    }
  });
}
