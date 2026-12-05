import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/receipt.dart';

/// The receipt carries the business data the owner fills in
/// Settings, the greeting names no fallback role, and dark mode is
/// the default until the owner picks otherwise.
void main() {
  String receipt({
    String email = '',
    String footer = 'Terima kasih.',
    String numberFormat = 'id',
  }) {
    return buildReceiptText(
      businessName: 'Toko Uji',
      address: 'Jl. Raya 1',
      phone: '0812',
      email: email,
      footer: footer,
      currencyCode: 'IDR',
      numberFormat: numberFormat,
      saleNumber: 'TOKO-20261205-0001',
      createdAt: '05/12/2026 21:41',
      cashier: 'Rafi',
      lines: const [(name: 'Kopi', qty: 2, price: 15000, total: 30000)],
      subtotal: 30000,
      discount: 0,
      service: 1500,
      tax: 3000,
      total: 34500,
      payments: const [(method: 'tunai', amount: 50000)],
      changeDue: 15500,
      currencySymbol: 'Rp',
    );
  }

  group('receipt uses the business settings', () {
    test('email and custom footer appear on the receipt', () {
      final text = receipt(
        email: 'toko@contoh.id',
        footer: 'Ditanggung sampai jumpa lagi.',
      );
      expect(text, contains('toko@contoh.id'));
      expect(text, contains('Ditanggung sampai jumpa lagi.'));
      expect(text, isNot(contains('Terima kasih.')));
    });

    test('an empty email is left off the receipt', () {
      final text = receipt();
      expect(text, contains('0812'));
      expect(text.split('\n').where((l) => l.contains('@')), isEmpty);
    });

    test('amounts follow the Indonesian number format', () {
      final text = receipt();
      expect(text, contains('2 x Rp15.000 = Rp30.000'));
      expect(text, contains('Biaya layanan: Rp1.500'));
      expect(text, contains('TOTAL: Rp34.500'));
    });

    test('amounts follow the English number format when set', () {
      final text = receipt(numberFormat: 'en');
      expect(text, contains('2 x Rp15,000 = Rp30,000'));
      expect(text, contains('TOTAL: Rp34,500'));
    });
  });

  group('no fallback role name is shown', () {
    test('the shell AppBar shows no operator name', () {
      final shell = File('lib/ui/screens/shell.dart').readAsStringSync();
      expect(shell, isNot(contains('session.name')));
      expect(shell, isNot(contains('Pemilik')));
    });

    test('the home greeting names a real operator or no one', () {
      final home = File('lib/ui/screens/home.dart').readAsStringSync();
      expect(home, contains("staffId == 'local-owner'"));
      expect(home, isNot(contains("session?.name ?? 'Admin'")));
    });
  });

  group('dark mode is the default', () {
    test('startup, provider, and settings all default to dark', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains("prefs.getString('ranpos_theme_mode') ?? 'dark'"));
      final state = File('lib/state/app_state.dart').readAsStringSync();
      expect(
        state,
        contains('StateProvider<ThemeMode>((_) => ThemeMode.dark)'),
      );
      final settings = File('lib/ui/screens/settings.dart').readAsStringSync();
      expect(
        settings,
        contains("prefs.getString('ranpos_theme_mode') ?? 'dark'"),
      );
    });
  });
}
