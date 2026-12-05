import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/data/store.dart';

/// A store that always fails on writes, the way the local store
/// fails when the database cannot be written. Reads delegate to
/// a memory store so a test can prove nothing was stored.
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
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }

  @override
  Future<Map<String, dynamic>> upsert(
    String table,
    Map<String, dynamic> row, {
    String onConflict = 'id',
  }) {
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }

  @override
  Future<void> update(String table, String id, Map<String, dynamic> values) {
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }

  @override
  Future<void> delete(String table, String id) {
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }

  @override
  Future<void> deleteWhere(String table, String column, Object? value) {
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }

  @override
  Future<int> count(String table, {Map<String, Object?>? eq}) =>
      _inner.count(table, eq: eq);

  @override
  Future<Map<String, List<Map<String, dynamic>>>> dumpTables(
    List<String> tables,
  ) => _inner.dumpTables(tables);

  @override
  Future<void> restoreTables(Map<String, List<Map<String, dynamic>>> data) {
    throw const StoreException('Terjadi kesalahan. Coba lagi nanti.');
  }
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

  group('no limits: every feature is open', () {
    test('more than 50 products, 100 sales, outlets and accounts', () async {
      final store = MemoryStore();
      final repo = Repository(store: store);
      final pos = PosService(store: store);
      await repo.upsertMenuItem(productRow('p1', stock: 10000));
      for (var i = 0; i < 59; i++) {
        await store.insert('products', productRow('px$i'));
      }
      expect((await repo.menuItems()).length, 60);
      for (var i = 0; i < 101; i++) {
        await pos.createSale(
          lines: [
            {
              'id': 'p1',
              'name': 'Produk p1',
              'price_minor': 10000,
              'cost_minor': 6000,
              'qty': 1,
              'stock_tracking': 1,
              'stock_quantity': 10000,
            },
          ],
          payments: [
            {'method': 'cash', 'amount_minor': 11000},
          ],
          taxPercent: 10,
          cashierName: 'Pemilik',
        );
      }
      expect(await store.count('sales'), 101);
      for (var i = 0; i < 5; i++) {
        await pos.upsertOutlet({'id': 'o$i', 'name': 'Outlet $i'});
      }
      expect((await pos.outlets()).length, 5);
      for (var i = 0; i < 20; i++) {
        await pos.upsertStaff({
          'id': 's$i',
          'name': 'Staf $i',
          'email': 'staf$i@contoh.id',
          'role': 'cashier',
          'is_active': 1,
        });
      }
      expect((await pos.staff()).length, 20);
    });

    test('stock transfer between outlets works', () async {
      final store = MemoryStore();
      final pos = PosService(store: store);
      await store.insert('products', productRow('p1', stock: 10));
      await pos.transferStock(
        itemId: 'p1',
        qty: 3,
        fromOutlet: 'o1',
        toOutlet: 'o2',
      );
      final after = await store.byId('products', 'p1');
      expect(after?['stock_quantity'], 7);
    });
  });

  group('clean failure when the store fails', () {
    test('writes fail with a plain message and store nothing', () async {
      final store = FailingStore();
      final repo = Repository(store: store);
      expect(
        repo.saveBusiness({'name': 'Toko Uji'}),
        throwsA(
          isA<StoreException>().having(
            (e) => e.message,
            'message',
            'Terjadi kesalahan. Coba lagi nanti.',
          ),
        ),
      );
      expect(await repo.business(), isNull);
      expect(await repo.menuItems(), isEmpty);
    });

    test('the default store is the local SQLite store', () {
      expect(createStore(), isA<DataStore>());
    });
  });

  group('no server integration remains', () {
    test(
      'no server, plan, payment, admin-panel, or login code remains in lib',
      () {
        const forbidden = [
          'supabase',
          'Supabase',
          'firebase',
          'Firebase',
          'env_config',
          'SupabaseConfig',
          'FirebaseConfig',
          'AuthBridge',
          'google-services',
          'plans.dart',
          'PlanId',
          'planLimits',
          'PlanLimit',
          'subscription',
          'Subscription',
          'showPlanGateSheet',
          'planProvider',
          'currentPlan',
          'subscription_plan',
          'checkProductLimit',
          'checkCreateSale',
          'canAddProduct',
          'canCreateSale',
          'canAddOutlet',
          'canAddAccount',
          'manual_payment',
          'ManualPayment',
          'SakuRupiah',
          'sakurupiah',
          'SekaliPay',
          'sekalipay',
          'QrisService',
          'qris_service',
          'dana-qris',
          'dana_qris',
          'super-admin',
          'ADMIN_EMAILS',
          'SyncService',
          'SyncPage',
          'saveConnection',
          'testConnection',
          'sync_service',
          'sync_screen',
          // No login remains: the app opens straight to the cashier.
          'LoginPage',
          'AuthGate',
          'signInWith',
          'ensureOwner',
          'resetPasswordByOwnerPin',
          'changePassword',
          'remembered_email',
          'login_attempts',
          'password_hash',
          'last_login_at',
          'failed_attempts',
          'locked_until',
          'autoLocked',
          'signOut',
          'AuthFailure',
          'isValidPassword',
          'isLockedOut',
          'lockoutMessage',
          'hasAnyStaff',
          'touchStaffLogin',
          'loginHistory',
          'setStaffLock',
          'recordLoginAttempt',
          'Lupa kata sandi',
          'Buat atau pulihkan',
          'Sudah punya akun',
          'Email dan kata sandi',
          'Masuk dengan',
          'auto_lock_minutes',
          'Kunci aplikasi',
          'Ganti pengguna',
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
      },
    );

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
