import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';

/// Round 6: a manual payment request records the plan as pending
/// so the owner can activate it with a PIN or from the web admin
/// panel after verifying the proof. The old plan stays active
/// until activation.
void main() {
  group('pending subscription fallback', () {
    test('pending plan is visible but the old plan stays active', () async {
      final pos = PosService(store: MemoryStore());
      expect(await pos.currentPlan(), PlanId.free);

      await pos.recordPendingSubscription(PlanId.starter, null);
      final usage = await pos.subscriptionUsage();
      expect(usage['plan'], PlanId.free);
      final sub = usage['subscription'] as Map<String, dynamic>;
      expect(sub['plan'], 'starter');
      expect(sub['status'], 'pending');
      expect(sub['external_ref'], isNull);
    });

    test('owner activation switches the plan and clears pending', () async {
      final pos = PosService(store: MemoryStore());
      await pos.recordPendingSubscription(PlanId.business, null);
      await pos.activatePlan(PlanId.business, 'Pemilik');
      expect(await pos.currentPlan(), PlanId.business);
      final usage = await pos.subscriptionUsage();
      final sub = usage['subscription'] as Map<String, dynamic>;
      expect(sub['status'], 'active');
      expect(sub['plan'], 'business');
    });
  });
}
