import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/repository.dart';

void main() {
  late MemoryStore store;
  late Repository repo;

  setUp(() async {
    store = MemoryStore();
    repo = Repository(store: store);
    await store.insert('tables', {
      'id': 't1',
      'label': 'Meja 1',
      'capacity': 4,
      'is_active': 1,
    });
    await store.insert('tables', {
      'id': 't2',
      'label': 'Meja 2',
      'capacity': 2,
      'is_active': 1,
    });
  });

  Future<String> book({
    String tableId = 't1',
    DateTime? at,
    int minutes = 120,
    String name = 'Budi',
  }) {
    return repo.createReservation(
      tableId: tableId,
      customerName: name,
      partySize: 2,
      reservedAt: at ?? DateTime(2026, 12, 10, 18, 0),
      durationMinutes: minutes,
    );
  }

  group('reservations', () {
    test('a reservation is stored as booked', () async {
      final id = await book();
      final row = await store.byId('reservations', id);
      expect(row?['status'], 'booked');
      expect(row?['customer_name'], 'Budi');
      expect(row?['duration_minutes'], 120);
    });

    test('an overlapping reservation for the same table is rejected', () async {
      await book();
      await expectLater(
        book(at: DateTime(2026, 12, 10, 19, 0)),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        book(at: DateTime(2026, 12, 10, 17, 0)),
        throwsA(isA<Exception>()),
      );
    });

    test(
      'a reservation starting when the previous one ends is allowed',
      () async {
        await book();
        final id = await book(at: DateTime(2026, 12, 10, 20, 0));
        expect(id.isNotEmpty, isTrue);
      },
    );

    test('the same time on another table is allowed', () async {
      await book();
      final id = await book(tableId: 't2');
      expect(id.isNotEmpty, isTrue);
    });

    test('a cancelled reservation stops blocking the table', () async {
      final id = await book();
      await repo.updateReservationStatus(id, 'cancelled');
      final other = await book(at: DateTime(2026, 12, 10, 19, 0));
      expect(other.isNotEmpty, isTrue);
    });

    test('seated and cancelled change the status', () async {
      final id = await book();
      await repo.updateReservationStatus(id, 'seated');
      expect((await store.byId('reservations', id))?['status'], 'seated');
      await repo.updateReservationStatus(id, 'cancelled');
      expect((await store.byId('reservations', id))?['status'], 'cancelled');
    });

    test('an unknown status or reservation is rejected', () async {
      final id = await book();
      await expectLater(
        repo.updateReservationStatus(id, 'nope'),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        repo.updateReservationStatus('missing', 'seated'),
        throwsA(isA<Exception>()),
      );
    });

    test('an empty name or a missing table is rejected', () async {
      await expectLater(
        repo.createReservation(
          tableId: 't1',
          customerName: '  ',
          partySize: 2,
          reservedAt: DateTime(2026, 12, 10, 18, 0),
        ),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        repo.createReservation(
          tableId: 'missing',
          customerName: 'Budi',
          partySize: 2,
          reservedAt: DateTime(2026, 12, 10, 18, 0),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('overlap math: touching is fine, containing overlaps', () {
      expect(
        reservationsOverlap(
          DateTime(2026, 12, 10, 18, 0),
          120,
          DateTime(2026, 12, 10, 20, 0),
          60,
        ),
        isFalse,
      );
      expect(
        reservationsOverlap(
          DateTime(2026, 12, 10, 18, 0),
          120,
          DateTime(2026, 12, 10, 18, 30),
          30,
        ),
        isTrue,
      );
      expect(
        reservationsOverlap(
          DateTime(2026, 12, 10, 18, 0),
          120,
          DateTime(2026, 12, 10, 17, 0),
          240,
        ),
        isTrue,
      );
      expect(
        reservationsOverlap(
          DateTime(2026, 12, 10, 18, 0),
          120,
          DateTime(2026, 12, 10, 21, 0),
          60,
        ),
        isFalse,
      );
    });
  });
}
