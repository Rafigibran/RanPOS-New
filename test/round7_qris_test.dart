import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/memory_store.dart';
import 'package:ranpos/data/pos_service.dart';
import 'package:ranpos/data/qris_service.dart';
import 'package:ranpos/data/sakurupiah_service.dart';

/// Round 7: dynamic QRIS from the owner's static merchant payload.
/// The Edge Function holds the secret; the app only renders the
/// returned string. These tests cover the app side of that call:
/// unavailable service, malformed replies, and the pending record
/// carrying the payment reference for owner PIN activation.
void main() {
  QrisService serviceWith(http.Response response) {
    return QrisService(
      client: MockClient((_) async => response),
      functionUrl: Uri.parse('https://example.supabase.co/functions/v1/x'),
      anonKey: 'test-key',
    );
  }

  group('QRIS service', () {
    test(
      '501 means the service is unavailable, not a payment failure',
      () async {
        final service = serviceWith(http.Response('{"error":"x"}', 501));
        await expectLater(
          service.createQris(PlanId.starter),
          throwsA(isA<PaymentServiceUnavailable>()),
        );
      },
    );

    test('404 means the service is unavailable', () async {
      final service = serviceWith(http.Response('Not found', 404));
      await expectLater(
        service.createQris(PlanId.starter),
        throwsA(isA<PaymentServiceUnavailable>()),
      );
    });

    test('other failures stay plain errors', () async {
      final service = serviceWith(http.Response('{"error":"x"}', 400));
      await expectLater(
        service.createQris(PlanId.starter),
        throwsA(isA<Exception>()),
      );
    });

    test('a good reply returns the code, reference and amount', () async {
      final service = serviceWith(
        http.Response(
          jsonEncode({
            'qris': '000201010212',
            'reference': 'RP1234567890',
            'amount': 49000,
            'plan': 'starter',
          }),
          200,
        ),
      );
      final result = await service.createQris(PlanId.starter);
      expect(result.qris, '000201010212');
      expect(result.reference, 'RP1234567890');
      expect(result.amount, 49000);
    });

    test('a reply without a code is rejected', () async {
      final service = serviceWith(
        http.Response(jsonEncode({'reference': 'RP1'}), 200),
      );
      await expectLater(
        service.createQris(PlanId.starter),
        throwsA(isA<Exception>()),
      );
    });

    test('the request carries the plan and its price', () async {
      Map<String, dynamic>? seen;
      final service = QrisService(
        client: MockClient((request) async {
          seen = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'qris': '000201010212',
              'reference': 'RP1',
              'amount': 199000,
            }),
            200,
          );
        }),
        functionUrl: Uri.parse('https://example.supabase.co/functions/v1/x'),
        anonKey: 'test-key',
      );
      await service.createQris(PlanId.business);
      expect(seen?['plan'], 'business');
      expect(seen?['amount_minor'], 199000);
    });
  });

  group('pending record carries the QRIS reference', () {
    test('reference is stored for the owner to match', () async {
      final pos = PosService(store: MemoryStore());
      await pos.recordPendingSubscription(PlanId.starter, 'RP1234567890');
      final usage = await pos.subscriptionUsage();
      final sub = usage['subscription'] as Map<String, dynamic>;
      expect(sub['status'], 'pending');
      expect(sub['external_ref'], 'RP1234567890');
    });
  });
}
