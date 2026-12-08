import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/schema.dart';
import 'package:ranpos/data/sqlite_store.dart';
import 'package:ranpos/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A version 1 database (no debts, debt_payments, or
/// reservations tables) upgraded to the current schema version:
/// the new tables appear, and rows written before the upgrade
/// survive.
void main() {
  test('upgrade from version 1 creates the new tables', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('ranpos-mig-test-');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final path = '${dir.path}/test.db';
    final oldStatements = localSchemaStatements
        .where((s) => !s.contains('debt') && !s.contains('reservation'))
        .toList();
    expect(
      oldStatements.any((s) => s.contains('CREATE TABLE IF NOT EXISTS debts')),
      isFalse,
    );
    var db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final statement in oldStatements) {
            await db.execute(statement);
          }
        },
      ),
    );
    await db.insert('products', {
      'id': 'p1',
      'name': 'Kopi',
      'price_minor': 15000,
    });
    await db.close();

    db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: localSchemaVersion,
        onCreate: (db, _) => createLocalSchema(db),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < localSchemaVersion) {
            await createLocalSchema(db);
          }
        },
      ),
    );
    final store = SqliteStore(opener: () async => db);
    final products = await store.list('products');
    expect(products.length, 1);
    expect(products.first['name'], 'Kopi');
    await store.insert('debts', {
      'id': 'd1',
      'customer_id': 'c1',
      'order_id': 'o1',
      'total_minor': 50000,
      'paid_minor': 0,
      'due_date': '2026-12-22',
      'status': 'open',
      'created_at': nowIso(),
    });
    await store.insert('reservations', {
      'id': 'r1',
      'table_id': 't1',
      'customer_name': 'Budi',
      'party_size': 2,
      'reserved_at': '2026-12-10T18:00:00.000',
      'duration_minutes': 120,
      'status': 'booked',
      'created_at': nowIso(),
    });
    expect((await store.list('debts')).length, 1);
    expect((await store.list('reservations')).length, 1);
    await db.close();
  });
}
