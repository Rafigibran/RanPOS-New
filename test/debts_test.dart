import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/backup_service.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/repository.dart';
import 'package:ranpos/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryStore store;
  late Repository repo;
  late PosService pos;

  setUp(() {
    store = MemoryStore();
    repo = Repository(store: store);
    pos = PosService(store: store);
  });

  Future<void> seedCustomerAndOrder() async {
    await store.insert('customers', {'id': 'c1', 'name': 'Budi'});
    await store.insert('sales', {
      'id': 'o1',
      'display_number': 'RAN-1',
      'order_type': 'takeaway',
      'order_status': 'completed',
      'payment_status': 'partially_paid',
      'total_minor': 100000,
      'created_at': nowIso(),
    });
    await store.insert('sale_payments', {
      'id': 'p1',
      'order_id': 'o1',
      'method': 'cash',
      'amount_minor': 40000,
      'status': 'confirmed',
      'paid_at': nowIso(),
    });
  }

  group('debts', () {
    test('createDebt stores an open debt with a date only due date', () async {
      await seedCustomerAndOrder();
      final due = DateTime(2026, 12, 22);
      final id = await repo.createDebt(
        customerId: 'c1',
        orderId: 'o1',
        totalMinor: 60000,
        dueDate: due,
      );
      final debt = await store.byId('debts', id);
      expect(debt?['status'], 'open');
      expect(debt?['paid_minor'], 0);
      expect(debt?['total_minor'], 60000);
      expect(debt?['due_date'], '2026-12-22');
      expect(debt?['customer_id'], 'c1');
    });

    test('createDebt without a customer is rejected', () async {
      await seedCustomerAndOrder();
      await expectLater(
        repo.createDebt(
          customerId: 'missing',
          orderId: 'o1',
          totalMinor: 60000,
          dueDate: DateTime(2026, 12, 22),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('a second open debt for the same order is rejected', () async {
      await seedCustomerAndOrder();
      await repo.createDebt(
        customerId: 'c1',
        orderId: 'o1',
        totalMinor: 60000,
        dueDate: DateTime(2026, 12, 22),
      );
      await expectLater(
        repo.createDebt(
          customerId: 'c1',
          orderId: 'o1',
          totalMinor: 10000,
          dueDate: DateTime(2026, 12, 22),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('installments settle the debt and the order', () async {
      await seedCustomerAndOrder();
      final id = await repo.createDebt(
        customerId: 'c1',
        orderId: 'o1',
        totalMinor: 60000,
        dueDate: DateTime(2026, 12, 22),
      );
      await repo.recordDebtPayment(
        id,
        amountMinor: 25000,
        method: 'transfer',
        note: 'Cicilan 1',
      );
      var debt = await store.byId('debts', id);
      expect(debt?['paid_minor'], 25000);
      expect(debt?['status'], 'open');
      var order = await store.byId('sales', 'o1');
      expect(order?['payment_status'], 'partially_paid');
      await repo.recordDebtPayment(id, amountMinor: 35000, method: 'cash');
      debt = await store.byId('debts', id);
      expect(debt?['paid_minor'], 60000);
      expect(debt?['status'], 'paid');
      order = await store.byId('sales', 'o1');
      expect(order?['payment_status'], 'paid');
      final payments = await repo.debtPayments(id);
      expect(payments.length, 2);
      expect(payments.first['method'], 'cash');
    });

    test('an installment larger than the remainder is rejected', () async {
      await seedCustomerAndOrder();
      final id = await repo.createDebt(
        customerId: 'c1',
        orderId: 'o1',
        totalMinor: 60000,
        dueDate: DateTime(2026, 12, 22),
      );
      await expectLater(
        repo.recordDebtPayment(id, amountMinor: 60001, method: 'cash'),
        throwsA(isA<Exception>()),
      );
      expect((await repo.debtPayments(id)).isEmpty, isTrue);
      final order = await store.byId('sales', 'o1');
      expect(order?['payment_status'], 'partially_paid');
    });

    test('a plain payment on the order advances its open debt', () async {
      await seedCustomerAndOrder();
      await repo.createDebt(
        customerId: 'c1',
        orderId: 'o1',
        totalMinor: 60000,
        dueDate: DateTime(2026, 12, 22),
      );
      await repo.recordPayment('o1', 'qris', 60000);
      final debts = await repo.debts();
      expect(debts.first['status'], 'paid');
      expect(debts.first['paid_minor'], 60000);
    });

    test('createSale with a due date creates the remainder debt', () async {
      await store.insert('customers', {'id': 'c1', 'name': 'Budi'});
      await store.insert('products', {
        'id': 'p1',
        'name': 'Kopi',
        'price_minor': 50000,
        'stock_quantity': 10,
        'stock_tracking': 0,
        'is_active': 1,
      });
      final orderId = await pos.createSale(
        lines: [
          {
            'id': 'p1',
            'name': 'Kopi',
            'price_minor': 50000,
            'unit_price_minor': 50000,
            'cost_minor': 30000,
            'qty': 1,
            'line_discount_minor': 0,
            'stock_tracking': 0,
            'stock_quantity': 10,
          },
        ],
        payments: [
          {'method': 'cash', 'amount_minor': 40000},
        ],
        taxPercent: 0,
        customerId: 'c1',
        debtDueDate: DateTime(2026, 12, 22),
      );
      final debts = await repo.debts();
      expect(debts.length, 1);
      expect(debts.first['order_id'], orderId);
      expect(debts.first['total_minor'], 10000);
      expect(debts.first['due_date'], '2026-12-22');
      final order = await store.byId('sales', orderId);
      expect(order?['payment_status'], 'partially_paid');
    });

    test('createSale without a customer refuses a debt', () async {
      await store.insert('products', {
        'id': 'p1',
        'name': 'Kopi',
        'price_minor': 50000,
        'stock_quantity': 10,
        'stock_tracking': 0,
        'is_active': 1,
      });
      await expectLater(
        pos.createSale(
          lines: [
            {
              'id': 'p1',
              'name': 'Kopi',
              'price_minor': 50000,
              'unit_price_minor': 50000,
              'cost_minor': 30000,
              'qty': 1,
              'line_discount_minor': 0,
              'stock_tracking': 0,
              'stock_quantity': 10,
            },
          ],
          payments: [
            {'method': 'cash', 'amount_minor': 40000},
          ],
          taxPercent: 0,
          debtDueDate: DateTime(2026, 12, 22),
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('overdue is computed from the due date, never stored', () {
      final now = DateTime(2026, 12, 8);
      expect(
        isDebtOverdue({'status': 'open', 'due_date': '2026-12-07'}, now),
        isTrue,
      );
      expect(
        isDebtOverdue({'status': 'open', 'due_date': '2026-12-08'}, now),
        isFalse,
      );
      expect(
        isDebtOverdue({'status': 'open', 'due_date': '2026-12-09'}, now),
        isFalse,
      );
      expect(
        isDebtOverdue({'status': 'paid', 'due_date': '2026-12-01'}, now),
        isFalse,
      );
      expect(debtRemaining({'total_minor': 60000, 'paid_minor': 25000}), 35000);
      expect(debtRemaining({'total_minor': 100, 'paid_minor': 150}), 0);
    });

    test('debts and installments ride along in backups', () async {
      SharedPreferences.setMockInitialValues({});
      await seedCustomerAndOrder();
      final dir = await Directory.systemTemp.createTemp('ranpos-debt-');
      try {
        final service = BackupService(
          store: store,
          directoryProvider: () async => dir,
          prefs: await SharedPreferences.getInstance(),
        );
        await repo.createDebt(
          customerId: 'c1',
          orderId: 'o1',
          totalMinor: 60000,
          dueDate: DateTime(2026, 12, 22),
        );
        final file = await service.runBackup(manual: true);
        final payload =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final tables = payload['tables'] as Map<String, dynamic>;
        expect((tables['debts'] as List).length, 1);
        expect((tables['debt_payments'] as List).length, 0);
        expect((tables['reservations'] as List).length, 0);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
