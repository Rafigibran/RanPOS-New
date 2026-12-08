import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/data/store.dart';

void main() {
  late MemoryStore store;
  late Repository repo;

  final from = DateTime.utc(2026, 12, 8);
  final to = DateTime.utc(2026, 12, 9);

  Future<void> seedSale({
    required String id,
    required String createdAt,
    required int total,
    String status = 'completed',
    required List<Map<String, dynamic>> items,
  }) async {
    await store.insert('sales', {
      'id': id,
      'display_number': id,
      'order_type': 'takeaway',
      'order_status': status,
      'payment_status': 'paid',
      'total_minor': total,
      'created_at': createdAt,
    });
    for (final item in items) {
      await store.insert('sale_items', {
        'id': newId(),
        'order_id': id,
        'menu_item_id': item['menu_item_id'],
        'item_name': item['name'],
        'price_minor': item['price'],
        'quantity': item['qty'],
      });
    }
  }

  setUp(() {
    store = MemoryStore();
    repo = Repository(store: store);
  });

  group('best sellers and busy hours', () {
    test('topProducts ranks by quantity, then revenue', () async {
      await seedSale(
        id: 's1',
        createdAt: '2026-12-08T07:30:00.000Z',
        total: 50000,
        items: [
          {'menu_item_id': 'p1', 'name': 'Kopi', 'price': 10000, 'qty': 3},
          {'menu_item_id': 'p2', 'name': 'Teh', 'price': 5000, 'qty': 2},
        ],
      );
      await seedSale(
        id: 's2',
        createdAt: '2026-12-08T08:15:00.000Z',
        total: 40000,
        items: [
          {'menu_item_id': 'p1', 'name': 'Kopi', 'price': 10000, 'qty': 1},
          {'menu_item_id': 'p3', 'name': 'Roti', 'price': 20000, 'qty': 2},
        ],
      );
      final top = await repo.topProducts(from: from, to: to);
      expect(top.length, 3);
      expect(top[0]['name'], 'Kopi');
      expect(top[0]['qty'], 4);
      expect(top[0]['value'], 40000);
      expect(top[1]['name'], 'Roti');
      expect(top[1]['qty'], 2);
      expect(top[1]['value'], 40000);
      expect(top[2]['name'], 'Teh');
    });

    test('topProducts ignores cancelled orders and other periods', () async {
      await seedSale(
        id: 's1',
        createdAt: '2026-12-08T07:30:00.000Z',
        total: 10000,
        items: [
          {'menu_item_id': 'p1', 'name': 'Kopi', 'price': 10000, 'qty': 1},
        ],
      );
      await seedSale(
        id: 's2',
        createdAt: '2026-12-08T07:30:00.000Z',
        total: 90000,
        status: 'cancelled',
        items: [
          {'menu_item_id': 'p2', 'name': 'Teh', 'price': 30000, 'qty': 3},
        ],
      );
      await seedSale(
        id: 's3',
        createdAt: '2026-12-01T07:30:00.000Z',
        total: 90000,
        items: [
          {'menu_item_id': 'p3', 'name': 'Roti', 'price': 30000, 'qty': 3},
        ],
      );
      final top = await repo.topProducts(from: from, to: to);
      expect(top.length, 1);
      expect(top[0]['name'], 'Kopi');
    });

    test('topProducts honours the limit', () async {
      for (var i = 0; i < 12; i++) {
        await seedSale(
          id: 's$i',
          createdAt: '2026-12-08T07:30:00.000Z',
          total: 10000,
          items: [
            {
              'menu_item_id': 'p$i',
              'name': 'Produk $i',
              'price': 10000,
              'qty': 1,
            },
          ],
        );
      }
      expect((await repo.topProducts(from: from, to: to)).length, 10);
      expect((await repo.topProducts(from: from, to: to, limit: 3)).length, 3);
    });

    test('salesByHour always returns 24 buckets', () async {
      await seedSale(
        id: 's1',
        createdAt: '2026-12-08T07:30:00.000Z',
        total: 50000,
        items: [],
      );
      await seedSale(
        id: 's2',
        createdAt: '2026-12-08T07:45:00.000Z',
        total: 30000,
        items: [],
      );
      await seedSale(
        id: 's3',
        createdAt: '2026-12-08T19:05:00.000Z',
        total: 20000,
        items: [],
      );
      await seedSale(
        id: 's4',
        createdAt: '2026-12-08T07:10:00.000Z',
        total: 99999,
        status: 'cancelled',
        items: [],
      );
      final buckets = await repo.salesByHour(from: from, to: to);
      expect(buckets.length, 24);
      final hour7 = DateTime.parse('2026-12-08T07:30:00.000Z').toLocal().hour;
      final hour19 = DateTime.parse('2026-12-08T19:05:00.000Z').toLocal().hour;
      expect(buckets[hour7]['orders'], 2);
      expect(buckets[hour7]['revenue'], 80000);
      expect(buckets[hour19]['orders'], 1);
      expect(buckets[hour19]['revenue'], 20000);
      for (var h = 0; h < 24; h++) {
        if (h == hour7 || h == hour19) continue;
        expect(buckets[h]['orders'], 0);
        expect(buckets[h]['revenue'], 0);
      }
    });
  });
}
