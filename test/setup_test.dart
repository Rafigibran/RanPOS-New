import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/state/app_state.dart';
import 'package:ranpos/ui/screens/setup.dart';
import 'package:ranpos/ui/theme.dart';

/// First-run setup: with an empty database the user fills the
/// business name and the owner name once. The business name is
/// saved to the business profile with the usual IDR and 10
/// percent tax defaults, the owner name becomes the owner
/// staff row, and the session carries the new name into the
/// cashier. Empty fields save nothing and keep the setup open.
void main() {
  Future<MemoryStore> pumpSetup(WidgetTester tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repoProvider.overrideWithValue(Repository(store: store)),
          posProvider.overrideWithValue(PosService(store: store)),
        ],
        child: MaterialApp(theme: RanTheme.dark(), home: const SetupPage()),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('setup saves the business and owner names', (tester) async {
    final store = await pumpSetup(tester);
    await tester.enterText(find.byType(TextField).first, 'Toko Budi');
    await tester.enterText(find.byType(TextField).last, 'Budi');
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();

    final biz = await Repository(store: store).business();
    expect(biz?['name'], 'Toko Budi');
    expect(biz?['tax_percent'], 10);
    final staff = await store.list('staff_users');
    expect(staff, hasLength(1));
    expect(staff.first['name'], 'Budi');
    expect(staff.first['role'], 'owner');
    expect(find.text('Nama pemilik'), findsNothing);
    expect(find.textContaining('Budi'), findsWidgets);
  });

  testWidgets('setup refuses empty names', (tester) async {
    final store = await pumpSetup(tester);
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();

    expect(await store.list('staff_users'), isEmpty);
    expect(await Repository(store: store).business(), isNull);
    expect(find.text('Nama pemilik'), findsOneWidget);
  });
}
