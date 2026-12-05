import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/state/app_state.dart';
import 'package:ranpos/ui/screens/pos.dart';
import 'package:ranpos/ui/theme.dart';

/// The cart sheet on a real phone rendered its promo and voucher
/// rows as a tall empty void: the expanded-field-plus-button
/// rows failed to lay out inside the bottom sheet, so they took
/// up space without painting. This test opens the sheet exactly
/// as the cashier screen does and checks the rows stack
/// compactly, one field height apart, with both apply buttons
/// present.
void main() {
  testWidgets('cart sheet promo rows stack compactly', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await store.insert('products', {
      'id': 'p1',
      'owner_id': MemoryStore.testOwnerId,
      'name': 'Nipis Madu',
      'description': '',
      'sku': 'SKU1',
      'barcode': '12345',
      'brand': '',
      'unit': 'pcs',
      'variant': '',
      'price_minor': 5000,
      'cost_minor': 3400,
      'wholesale_price_minor': 0,
      'customer_price_minor': 0,
      'qty_price_json': null,
      'stock_quantity': 10,
      'low_stock_threshold': 2,
      'is_active': 1,
      'stock_tracking': 1,
      'tax_inclusive': 0,
      'category_id': null,
      'photo_path': null,
      'batch_no': '',
      'lot_no': '',
      'expiry_date': '',
      'location': '',
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repoProvider.overrideWithValue(Repository(store: store)),
          posProvider.overrideWithValue(PosService(store: store)),
        ],
        child: MaterialApp(
          theme: RanTheme.dark(),
          home: const PosPage(lang: 'id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '12345');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat Keranjang dan Bayar'));
    await tester.pumpAndSettle();

    expect(find.text('Keranjang'), findsOneWidget);
    expect(find.text('Kode promo'), findsOneWidget);
    expect(find.text('Kode voucher'), findsOneWidget);
    expect(find.text('Pakai'), findsNWidgets(2));

    Rect rect(String label) => tester.getRect(find.text(label).first);
    final promo = rect('Kode promo');
    final voucher = rect('Kode voucher');
    final subtotal = rect('Subtotal');
    expect(
      subtotal.top - voucher.top,
      lessThan(90),
      reason: 'voucher row to totals must be one field height, not a void',
    );
    expect(
      voucher.top - promo.top,
      lessThan(90),
      reason: 'promo row to voucher row must be one field height',
    );
  });
}
