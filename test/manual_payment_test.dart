import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/manual_payment_service.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/store.dart';

/// Manual QRIS payment: the request records a payment row with the
/// proof path and a pending subscription row sharing one reference.
/// The old plan stays active until the owner approves the payment.
void main() {
  group('payment reference', () {
    test('references carry the plan, use safe characters, and differ', () {
      final refs = <String>{};
      for (var i = 0; i < 50; i++) {
        final ref = newPaymentReference(PlanId.starter);
        expect(ref, startsWith('RANPOS-STARTER-'));
        expect(ref, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
        refs.add(ref);
      }
      expect(refs.length, 50);
      expect(
        newPaymentReference(PlanId.business),
        startsWith('RANPOS-BUSINESS-'),
      );
    });
  });

  group('amount parsing', () {
    test('grouping dots, spaces, and the Rp label are ignored', () {
      expect(parseAmountMinor('49000'), 49000);
      expect(parseAmountMinor('49.000'), 49000);
      expect(parseAmountMinor('Rp 49.000'), 49000);
      expect(parseAmountMinor(' 199000 '), 199000);
    });

    test('empty, zero, and non-numeric input parse to null', () {
      expect(parseAmountMinor(''), isNull);
      expect(parseAmountMinor('0'), isNull);
      expect(parseAmountMinor('abc'), isNull);
      expect(parseAmountMinor('Rp'), isNull);
    });
  });

  group('submit', () {
    test('records the payment and the pending subscription', () async {
      final store = MemoryStore();
      String? uploadedPath;
      final service = ManualPaymentService(
        store: store,
        uploadProof: (path, bytes, contentType) async {
          uploadedPath = path;
          expect(bytes, [1, 2, 3]);
          expect(contentType, 'image/jpeg');
          return path;
        },
      );

      final ref = await service.submit(
        plan: PlanId.starter,
        amountMinor: 49000,
        proofBytes: [1, 2, 3],
        proofContentType: 'image/jpeg',
        submittedBy: 'Pemilik',
      );

      expect(uploadedPath, '${MemoryStore.testOwnerId}/$ref.jpg');
      final payments = await store.list('manual_payments');
      expect(payments, hasLength(1));
      final payment = payments.first;
      expect(payment['plan'], 'starter');
      expect(payment['status'], 'pending');
      expect(payment['amount_minor'], 49000);
      expect(payment['expected_minor'], 49000);
      expect(payment['proof_path'], uploadedPath);
      expect(payment['reference'], ref);
      expect(payment['submitted_by'], 'Pemilik');
      final subs = await store.list('subscriptions');
      expect(subs, hasLength(1));
      expect(subs.first['status'], 'pending');
      expect(subs.first['external_ref'], ref);
    });

    test(
      'a different paid amount is stored next to the expected one',
      () async {
        final store = MemoryStore();
        final service = ManualPaymentService(
          store: store,
          uploadProof: (path, _, _) async => path,
        );
        await service.submit(
          plan: PlanId.business,
          amountMinor: 200000,
          proofBytes: [9],
          proofContentType: 'image/png',
          submittedBy: 'Kasir',
        );
        final payments = await store.list('manual_payments');
        expect(payments.first['amount_minor'], 200000);
        expect(payments.first['expected_minor'], 199000);
        expect(
          (payments.first['proof_path'] as String).endsWith('.png'),
          isTrue,
        );
      },
    );

    test('free plan, empty proof, and bad amount are rejected', () async {
      final service = ManualPaymentService(
        store: MemoryStore(),
        uploadProof: (path, _, _) async => path,
      );
      await expectLater(
        service.submit(
          plan: PlanId.free,
          amountMinor: 1,
          proofBytes: [1],
          proofContentType: 'image/jpeg',
          submittedBy: 'Pemilik',
        ),
        throwsA(isA<StoreException>()),
      );
      await expectLater(
        service.submit(
          plan: PlanId.starter,
          amountMinor: 49000,
          proofBytes: [],
          proofContentType: 'image/jpeg',
          submittedBy: 'Pemilik',
        ),
        throwsA(isA<StoreException>()),
      );
      await expectLater(
        service.submit(
          plan: PlanId.starter,
          amountMinor: 0,
          proofBytes: [1],
          proofContentType: 'image/jpeg',
          submittedBy: 'Pemilik',
        ),
        throwsA(isA<StoreException>()),
      );
    });

    test('an upload failure is a plain connection message', () async {
      final service = ManualPaymentService(
        store: MemoryStore(),
        uploadProof: (_, _, _) async => throw Exception('boom'),
      );
      await expectLater(
        service.submit(
          plan: PlanId.starter,
          amountMinor: 49000,
          proofBytes: [1],
          proofContentType: 'image/jpeg',
          submittedBy: 'Pemilik',
        ),
        throwsA(
          isA<StoreException>().having(
            (e) => e.message,
            'message',
            contains('tidak bisa diunggah'),
          ),
        ),
      );
    });
  });
}
