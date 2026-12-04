import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/cart.dart';
import 'package:ranpos/core/permissions.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/core/receipt.dart';
import 'package:ranpos/core/sync_queue.dart';

void main() {
  group('cart totals', () {
    const lines = [
      CartLine(itemId: 'a', name: 'Pisang', unitPriceMinor: 12000, qty: 2),
      CartLine(itemId: 'b', name: 'Kentang', unitPriceMinor: 15000, qty: 1),
    ];
    test('subtotal, 10 percent tax, total', () {
      final t = calcSaleTotals(lines: lines, taxPercent: 10);
      expect(t.subtotal, 39000);
      expect(t.tax, 3900);
      expect(t.total, 42900);
    });
    test('per line discount is capped at line gross', () {
      const discounted = [
        CartLine(
          itemId: 'a',
          name: 'Pisang',
          unitPriceMinor: 12000,
          qty: 1,
          lineDiscountMinor: 99999,
        ),
      ];
      final t = calcSaleTotals(lines: discounted, taxPercent: 0);
      expect(t.total, 0);
    });
    test('transaction percent discount applies before tax', () {
      final t = calcSaleTotals(
        lines: lines,
        transactionDiscountPercent: 10,
        taxPercent: 10,
      );
      expect(t.transactionDiscount, 3900);
      expect(t.total, 38610);
    });
    test('tax inclusive extracts tax without changing total', () {
      final t = calcSaleTotals(
        lines: lines,
        taxPercent: 10,
        taxInclusive: true,
      );
      expect(t.total, 39000);
      expect(t.tax, 3545);
    });
    test('service charge is added before tax', () {
      final t = calcSaleTotals(lines: lines, taxPercent: 10, servicePercent: 5);
      expect(t.service, 1950);
      expect(t.total, 45045);
    });
    test('rounding to nearest 500', () {
      expect(roundToNearest(42900, 500), 43000);
      expect(roundToNearest(42700, 500), 42500);
    });
    test('change and remaining due', () {
      expect(calcChangeDue(paid: 50000, total: 42900), 7100);
      expect(calcChangeDue(paid: 10000, total: 42900), 0);
      expect(remainingDue(total: 42900, paid: 10000), 32900);
    });
    test('split payment validation', () {
      expect(isValidSplit([20000, 22900], 42900, allowPartial: false), true);
      expect(isValidSplit([10000], 42900, allowPartial: false), false);
      expect(isValidSplit([10000], 42900, allowPartial: true), true);
      expect(isValidSplit([0, 100], 42900), false);
      expect(isValidSplit([], 42900), false);
    });
    test('cogs sums cost times qty', () {
      const withCost = [
        CartLine(
          itemId: 'a',
          name: 'Pisang',
          unitPriceMinor: 12000,
          costMinor: 7000,
          qty: 2,
        ),
      ];
      final t = calcSaleTotals(lines: withCost, taxPercent: 0);
      expect(t.cogs, 14000);
    });
  });

  group('plan limits', () {
    test('FREE allows 49 products, blocks the 51st addition check', () {
      final free = planLimits[PlanId.free]!;
      expect(canAddProduct(free, 49), true);
      expect(canAddProduct(free, 50), false);
      expect(
        () => checkAddProduct(free, 50),
        throwsA(isA<PlanLimitException>()),
      );
    });
    test('FREE allows 99 sales, blocks at 100', () {
      final free = planLimits[PlanId.free]!;
      expect(canCreateSale(free, 99), true);
      expect(canCreateSale(free, 100), false);
      expect(
        () => checkCreateSale(free, 100),
        throwsA(isA<PlanLimitException>()),
      );
    });
    test('STARTER and BUSINESS have no monthly sale cap', () {
      expect(canCreateSale(planLimits[PlanId.starter]!, 100000), true);
      expect(canCreateSale(planLimits[PlanId.business]!, 100000), true);
    });
    test('outlet limits follow plan', () {
      expect(canAddOutlet(planLimits[PlanId.free]!, 1), false);
      expect(canAddOutlet(planLimits[PlanId.business]!, 2), true);
    });
  });

  group('permissions', () {
    test('cashier cannot view cost or finance, needs approval', () {
      expect(Permissions.canViewCost(StaffRole.cashier), false);
      expect(Permissions.canViewFinance(StaffRole.cashier), false);
      expect(Permissions.canApproveDiscount(StaffRole.cashier), false);
      expect(Permissions.canApproveReturn(StaffRole.cashier), false);
      expect(Permissions.canSell(StaffRole.cashier), true);
    });
    test('owner can do everything, manager cannot manage staff', () {
      expect(Permissions.canManageStaff(StaffRole.owner), true);
      expect(Permissions.canManageStaff(StaffRole.manager), false);
      expect(Permissions.canViewCost(StaffRole.manager), true);
    });
  });

  group('sync idempotency', () {
    test('same idempotency key is enqueued once', () {
      const item = SyncItem(
        idempotencyKey: 'sale-1',
        entity: 'sale',
        entityId: '1',
        payloadJson: '{}',
      );
      final queue = enqueueUnique([item], item);
      expect(queue.length, 1);
      expect(pendingCount(queue), 1);
    });
    test('markSynced removes, markFailed counts attempts', () {
      const item = SyncItem(
        idempotencyKey: 'sale-1',
        entity: 'sale',
        entityId: '1',
        payloadJson: '{}',
      );
      final failed = markFailed([item], 'sale-1');
      expect(failed.first.attempts, 1);
      expect(failed.first.status, 'failed');
      expect(markSynced(failed, 'sale-1'), isEmpty);
    });
  });

  group('receipt text', () {
    test('receipt contains business, lines, totals and payment', () {
      final text = buildReceiptText(
        businessName: 'RanPOS Test',
        address: 'Lombok',
        phone: '0812',
        saleNumber: 'RAN-20261204-0001',
        createdAt: '2026-12-04',
        cashier: 'Admin',
        lines: const [(name: 'Pisang', qty: 1, price: 12000, total: 12000)],
        subtotal: 12000,
        discount: 0,
        service: 0,
        tax: 1200,
        total: 13200,
        payments: const [(method: 'cash', amount: 15000)],
        changeDue: 1800,
        currencySymbol: 'Rp',
      );
      expect(text, contains('RanPOS Test'));
      expect(text, contains('RAN-20261204-0001'));
      expect(text, contains('TOTAL: Rp13200'));
      expect(text, contains('Kembalian: Rp1800'));
      expect(text.contains('—'), false);
    });
  });
}
