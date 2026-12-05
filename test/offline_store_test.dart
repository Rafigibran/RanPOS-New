import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/schema.dart';
import 'package:ranpos/data/sqlite_store.dart';
import 'package:ranpos/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The real SQLite store against a fresh temporary file database
/// per test: the same schema, the same SQL, no file on the phone.
/// A shared in-memory database would leak rows between tests,
/// because the factory caches one database per path.
Future<SqliteStore> openTestStore() async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp('ranpos-store-test-');
  addTearDown(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });
  final db = await databaseFactoryFfi.openDatabase(
    '${dir.path}/test.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        for (final statement in localSchemaStatements) {
          await db.execute(statement);
        }
      },
    ),
  );
  return SqliteStore(opener: () async => db);
}

void main() {
  group('sqlite store', () {
    test('insert, list, byId, update, and delete round trip', () async {
      final store = await openTestStore();
      await store.insert('products', {
        'id': 'p1',
        'name': 'Kopi',
        'price_minor': 15000,
        'stock_quantity': 4,
        'is_active': 1,
      });
      final rows = await store.list('products');
      expect(rows.length, 1);
      expect(rows.first['name'], 'Kopi');
      expect(rows.first['owner_id'], localOwnerId);

      final one = await store.byId('products', 'p1');
      expect(one?['price_minor'], 15000);

      await store.update('products', 'p1', {'stock_quantity': 2});
      expect((await store.byId('products', 'p1'))?['stock_quantity'], 2);

      expect(await store.count('products'), 1);
      await store.delete('products', 'p1');
      expect(await store.byId('products', 'p1'), isNull);
      expect(await store.count('products'), 0);
    });

    test('boolean columns round trip as 0 and 1', () async {
      final store = await openTestStore();
      await store.insert('products', {
        'id': 'p1',
        'name': 'Kopi',
        'is_active': true,
        'stock_tracking': false,
      });
      final row = await store.byId('products', 'p1');
      expect(row?['is_active'], 1);
      expect(row?['stock_tracking'], 0);
    });

    test('upsert replaces the row on the same id', () async {
      final store = await openTestStore();
      await store.insert('products', {
        'id': 'p1',
        'name': 'Kopi',
        'price_minor': 15000,
      });
      await store.upsert('products', {
        'id': 'p1',
        'name': 'Kopi Gula Aren',
        'price_minor': 18000,
      });
      final row = await store.byId('products', 'p1');
      expect(row?['name'], 'Kopi Gula Aren');
      expect(row?['price_minor'], 18000);
      expect(await store.count('products'), 1);
    });

    test('upsert on the settings key replaces the value', () async {
      final store = await openTestStore();
      await store.upsert('app_settings', {
        'key': 'receipt_prefix',
        'value': 'RAN',
      }, onConflict: 'key');
      await store.upsert('app_settings', {
        'key': 'receipt_prefix',
        'value': 'TOK',
      }, onConflict: 'key');
      final rows = await store.list('app_settings');
      expect(rows.length, 1);
      expect(rows.first['value'], 'TOK');
    });

    test('whereEq filters, orders, and limits', () async {
      final store = await openTestStore();
      for (var i = 0; i < 5; i++) {
        await store.insert('products', {
          'id': 'p$i',
          'name': 'Produk $i',
          'price_minor': i * 1000,
          'is_active': i.isEven ? 1 : 0,
        });
      }
      final active = await store.whereEq(
        'products',
        'is_active',
        1,
        orderBy: 'price_minor',
        descending: true,
      );
      expect(active.map((r) => r['id']), ['p4', 'p2', 'p0']);
      final limited = await store.list('products', limit: 2);
      expect(limited.length, 2);
      final missing = await store.whereEq('products', 'category_id', null);
      expect(missing.length, 5);
    });

    test('deleteWhere removes only matching rows', () async {
      final store = await openTestStore();
      await store.insert('products', {'id': 'p1', 'name': 'A'});
      await store.insert('products', {'id': 'p2', 'name': 'B'});
      await store.deleteWhere('products', 'id', 'p1');
      expect((await store.list('products')).map((r) => r['id']), ['p2']);
    });

    test('unique indexes fail with a plain message', () async {
      final store = await openTestStore();
      await store.insert('sales', {
        'id': 's1',
        'display_number': 'RAN-1',
        'order_type': 'takeaway',
      });
      await expectLater(
        store.insert('sales', {
          'id': 's2',
          'display_number': 'RAN-1',
          'order_type': 'takeaway',
        }),
        throwsA(
          isA<StoreException>().having(
            (e) => e.message,
            'message',
            'Terjadi kesalahan. Coba lagi nanti.',
          ),
        ),
      );
    });

    test('unknown tables fail with a plain message', () async {
      final store = await openTestStore();
      await expectLater(
        store.list('tidak_ada'),
        throwsA(isA<StoreException>()),
      );
    });

    test('dump and restore round trip every table', () async {
      final first = await openTestStore();
      await first.insert('products', {'id': 'p1', 'name': 'Kopi'});
      await first.insert('staff_users', {
        'id': 'u1',
        'name': 'Pemilik',
        'role': 'owner',
      });
      final dump = await first.dumpTables(backupTables);
      expect(dump['products']?.length, 1);
      expect(dump['staff_users']?.length, 1);
      expect(dump['sales'], isEmpty);

      final second = await openTestStore();
      await second.restoreTables(dump);
      expect((await second.byId('products', 'p1'))?['name'], 'Kopi');
      expect((await second.byId('staff_users', 'u1'))?['role'], 'owner');
      expect(await second.count('sales'), 0);
    });
  });
}
