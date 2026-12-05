import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/data/store.dart';

/// A store that always fails on writes, the way the real store
/// fails when the data cannot be reached. Reads delegate to a
/// memory store so a test can prove nothing was stored.
class FailingStore implements DataStore {
  final MemoryStore _inner = MemoryStore();

  @override
  Future<String?> ownerId() => _inner.ownerId();

  @override
  Future<List<Map<String, dynamic>>> list(
    String table, {
    Map<String, Object?>? eq,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) => _inner.list(
    table,
    eq: eq,
    orderBy: orderBy,
    descending: descending,
    limit: limit,
  );

  @override
  Future<Map<String, dynamic>?> byId(String table, String id) =>
      _inner.byId(table, id);

  @override
  Future<List<Map<String, dynamic>>> whereEq(
    String table,
    String column,
    Object? value, {
    String? orderBy,
    bool descending = false,
    int? limit,
  }) => _inner.whereEq(
    table,
    column,
    value,
    orderBy: orderBy,
    descending: descending,
    limit: limit,
  );

  @override
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) {
    throw const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }

  @override
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  }) {
    throw const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }

  @override
  Future<void> update(String table, String id, Map<String, dynamic> values) {
    throw const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }

  @override
  Future<void> delete(String table, String id) {
    throw const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }

  @override
  Future<void> deleteWhere(String table, String column, Object? value) {
    throw const StoreException('Periksa koneksi internet, lalu coba lagi.');
  }

  @override
  Future<int> count(String table, {Map<String, Object?>? eq}) =>
      _inner.count(table, eq: eq);
}

Map<String, dynamic> productRow(String id, {int stock = 10}) => {
  'id': id,
  'name': 'Produk $id',
  'category_id': null,
  'price_minor': 10000,
  'cost_minor': 6000,
  'stock_tracking': 1,
  'stock_quantity': stock,
  'is_active': 1,
  'low_stock_threshold': 2,
  'created_at': nowIso(),
  'updated_at': nowIso(),
};

void main() {
  group('direct writes to the store', () {
    test('business profile and product round trip through the store', () async {
      final store = MemoryStore();
      final repo = Repository(store: store);
      await repo.saveBusiness({
        'name': 'Toko Uji',
        'currency_code': 'IDR',
        'currency_symbol': 'Rp',
        'tax_percent': 10,
        'tax_inclusive': false,
        'address': '',
        'phone': '',
        'service_percent': 0,
      });
      final biz = await repo.business();
      expect(biz?['name'], 'Toko Uji');
      expect(biz?['tax_percent'], 10);

      await repo.upsertMenuItem(productRow('p1'));
      final items = await repo.menuItems();
      expect(items.length, 1);
      expect(items.first['name'], 'Produk p1');

      await repo.adjustStock('p1', -3, 'test', null);
      final after = await repo.menuItems();
      expect(after.first['stock_quantity'], 7);
      final movements = await repo.stockMovements();
      expect(movements.length, 1);
      expect(movements.first['delta'], -3);
    });

    test('a sale writes sale, items, payment and reduces stock', () async {
      final store = MemoryStore();
      final repo = Repository(store: store);
      final pos = PosService(store: store);
      await repo.upsertMenuItem(productRow('p1', stock: 5));
      final orderId = await pos.createSale(
        lines: [
          {
            'id': 'p1',
            'name': 'Produk p1',
            'price_minor': 10000,
            'cost_minor': 6000,
            'qty': 2,
            'stock_tracking': 1,
            'stock_quantity': 5,
          },
        ],
        payments: [
          {'method': 'cash', 'amount_minor': 22000},
        ],
        taxPercent: 10,
        cashierName: 'Pemilik',
      );
      expect(orderId.isNotEmpty, isTrue);
      final order = await repo.orderById(orderId);
      expect(order?['total_minor'], 22000);
      expect(order?['payment_status'], 'paid');
      expect((await repo.orderItems(orderId)).length, 1);
      expect((await repo.paymentsFor(orderId)).length, 1);
      final items = await repo.menuItems();
      expect(items.first['stock_quantity'], 3);
    });

    test('settings round trip through the store', () async {
      final store = MemoryStore();
      final repo = Repository(store: store);
      await repo.setSetting('receipt_prefix', 'RAN');
      expect(await repo.getSetting('receipt_prefix'), 'RAN');
      final all = await repo.allSettings();
      expect(all['receipt_prefix'], 'RAN');
    });
  });

  group('package limits on the new layer', () {
    test('FREE stops at 50 active products', () async {
      final store = MemoryStore();
      final pos = PosService(store: store);
      for (var i = 0; i < 50; i++) {
        await store.insert('products', productRow('p$i'));
      }
      expect(pos.checkProductLimit, throwsA(isA<PlanLimitException>()));
    });

    test('FREE stops at 100 sales in a month', () async {
      final store = MemoryStore();
      final pos = PosService(store: store);
      final now = nowIso();
      for (var i = 0; i < 100; i++) {
        await store.insert('sales', {
          'id': 's$i',
          'display_number': 'RAN-$i',
          'order_type': 'takeaway',
          'order_status': 'completed',
          'total_minor': 10000,
          'created_at': now,
        });
      }
      await expectLater(
        pos.createSale(
          lines: [
            {
              'id': 'p1',
              'name': 'Produk p1',
              'price_minor': 10000,
              'qty': 1,
              'stock_tracking': 0,
              'stock_quantity': 0,
            },
          ],
          payments: [],
        ),
        throwsA(isA<PlanLimitException>()),
      );
    });

    test('BUSINESS allows more than 50 products', () async {
      final store = MemoryStore();
      final pos = PosService(store: store);
      await pos.setPlan(PlanId.business);
      for (var i = 0; i < 51; i++) {
        await store.insert('products', productRow('p$i'));
      }
      await pos.checkProductLimit();
    });
  });

  group('clean failure when the store cannot be reached', () {
    test('writes fail with a plain message and store nothing', () async {
      final store = FailingStore();
      final repo = Repository(store: store);
      expect(
        repo.saveBusiness({'name': 'Toko Uji'}),
        throwsA(
          isA<StoreException>().having(
            (e) => e.message,
            'message',
            'Periksa koneksi internet, lalu coba lagi.',
          ),
        ),
      );
      expect(await repo.business(), isNull);
      expect(await repo.menuItems(), isEmpty);
    });

    test(
      'the default store fails plainly when the build has no setup',
      () async {
        // In tests no build configuration is supplied, so the real
        // store must fail instead of pretending to save locally.
        final repo = Repository();
        await expectLater(repo.business(), throwsA(isA<StoreException>()));
        try {
          await repo.business();
          fail('expected a StoreException');
        } on StoreException catch (e) {
          expect(e.message, isNot(contains('Exception')));
          expect(e.message.toLowerCase(), isNot(contains('supabase')));
        }
      },
    );
  });

  group('backend detail menu is gone', () {
    test('no backend form, credential storage, or sync screen remains', () {
      const forbidden = [
        '_ServerBackupForm',
        'SupabaseBackup',
        'saveConnection',
        'testConnection',
        'supabase_url',
        'supabase_key',
        'SyncService',
        'SyncPage',
        'class RanDb',
        'package:sqflite',
        'sync_screen.dart',
        'supabase_backup.dart',
        'sync_service.dart',
        'db.dart',
        'SakuRupiahService',
        'sakurupiah',
        'sakurupiah_service',
        'sakurupiah-create',
        'sakurupiah-webhook',
        'QrisService',
        'qris_service',
        'qris_payment',
        'dana-qris',
        'dana_qris',
        'SekaliPayService',
        'sekalipay_service',
        'sekalipay-payment',
        'sekalipay',
      ];
      final hits = <String>[];
      final libDir = Directory('lib');
      for (final file in libDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final text = file.readAsStringSync();
        for (final word in forbidden) {
          if (text.contains(word)) {
            hits.add('${file.path}: $word');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no UI screen asks for a backend address or access key', () {
      const forbiddenUi = [
        'Alamat server',
        'Kunci akses',
        'Cadangan ke server',
      ];
      final hits = <String>[];
      final uiDir = Directory('lib/ui');
      for (final file in uiDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final text = file.readAsStringSync();
        for (final word in forbiddenUi) {
          if (text.contains(word)) hits.add('${file.path}: $word');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });
}
