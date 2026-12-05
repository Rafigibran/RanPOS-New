import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/sekalipay_service.dart';

/// The gateway service talks only to the owner-deployed Edge
/// Function, which holds the gateway credentials server-side.
/// These tests pin the response contract: invoice parsing for
/// every pay-detail shape, the unavailable vs rejected split,
/// the error-code mapping, the status check, and the single
/// safe retry on timeout with the same reference.
void main() {
  final functionUrl = Uri.parse('https://contoh.supabase.co/functions/v1/x');

  SekaliPayService serviceWith(
    Future<http.Response> Function(http.Request) handler,
  ) {
    return SekaliPayService(
      client: MockClient(handler),
      functionUrl: functionUrl,
      anonKey: 'anon',
      accessToken: () => 'user-jwt',
    );
  }

  Map<String, dynamic> invoiceJson({
    String ref = 'RANPOS-STARTER-1-AB12',
    String? qrLink,
    String? virtualAccount,
    String? checkoutUrl,
  }) => {
    'merchant_ref_id': ref,
    'invoice': 'SPY1791446400K3QZ',
    'amount': 49000,
    'fee': 75,
    'total': 49075,
    'fee_bearer': 'customer',
    'net_amount': 49000,
    'payment_code': 'QRIS_SP',
    'payment_name': 'QRIS',
    'payment_link': 'https://sekalipay.com/payment/SPY1791446400K3QZ',
    'qr_link': qrLink,
    'virtual_account': virtualAccount,
    'checkout_url': checkoutUrl,
    'expired_at': '2026-10-08T08:30:00.000000Z',
    'status': 'pending',
  };

  group('invoice creation', () {
    test('parses a QR invoice', () async {
      final service = serviceWith(
        (_) async => http.Response(
          jsonEncode(invoiceJson(qrLink: 'https://x/qris')),
          200,
        ),
      );
      final invoice = await service.createInvoice(
        plan: PlanId.starter,
        merchantRefId: 'RANPOS-STARTER-1-AB12',
        customerName: 'Pemilik',
        customerEmail: 'pemilik@contoh.id',
        customerPhone: '081200000000',
      );
      expect(invoice.invoice, 'SPY1791446400K3QZ');
      expect(invoice.total, 49075);
      expect(invoice.qrLink, 'https://x/qris');
      expect(invoice.virtualAccount, isNull);
      expect(invoice.paymentLink, contains('sekalipay.com/payment/'));
    });

    test('parses a virtual account invoice', () async {
      final service = serviceWith(
        (_) async => http.Response(
          jsonEncode(invoiceJson(virtualAccount: '8808001234567890')),
          200,
        ),
      );
      final invoice = await service.createInvoice(
        plan: PlanId.business,
        merchantRefId: 'RANPOS-BUSINESS-1-AB12',
        customerName: 'Pemilik',
        customerEmail: 'pemilik@contoh.id',
        customerPhone: '081200000000',
      );
      expect(invoice.virtualAccount, '8808001234567890');
      expect(invoice.qrLink, isNull);
    });

    test('sends the plan price and the caller reference', () async {
      Map<String, dynamic>? sent;
      final service = serviceWith((req) async {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode(invoiceJson()), 200);
      });
      await service.createInvoice(
        plan: PlanId.starter,
        merchantRefId: 'RANPOS-STARTER-9-ZZ99',
        customerName: 'Pemilik',
        customerEmail: 'pemilik@contoh.id',
        customerPhone: '081200000000',
      );
      expect(sent?['action'], 'create');
      expect(sent?['plan'], 'starter');
      expect(sent?['amount_minor'], 49000);
      expect(sent?['merchant_ref_id'], 'RANPOS-STARTER-9-ZZ99');
    });

    test('missing invoice fields are a plain error, not a crash', () async {
      final service = serviceWith(
        (_) async => http.Response(jsonEncode({'status': 'pending'}), 200),
      );
      expect(
        service.createInvoice(
          plan: PlanId.starter,
          merchantRefId: 'RANPOS-STARTER-1-AB12',
          customerName: 'Pemilik',
          customerEmail: 'pemilik@contoh.id',
          customerPhone: '081200000000',
        ),
        throwsA(isA<SekaliPayError>()),
      );
    });
  });

  group('unavailable vs rejected', () {
    test('404 and 501 mean unavailable, other statuses do not', () {
      expect(gatewayUnavailableStatus(404), isTrue);
      expect(gatewayUnavailableStatus(501), isTrue);
      expect(gatewayUnavailableStatus(200), isFalse);
      expect(gatewayUnavailableStatus(400), isFalse);
      expect(gatewayUnavailableStatus(500), isFalse);
    });

    test('404 and 501 throw the unavailable exception', () async {
      for (final status in [404, 501]) {
        final service = serviceWith(
          (_) async =>
              http.Response('{"code":"GATEWAY_NOT_CONFIGURED"}', status),
        );
        await expectLater(
          service.createInvoice(
            plan: PlanId.starter,
            merchantRefId: 'RANPOS-STARTER-1-AB12',
            customerName: 'Pemilik',
            customerEmail: 'pemilik@contoh.id',
            customerPhone: '081200000000',
          ),
          throwsA(isA<SekaliPayUnavailable>()),
        );
      }
    });

    test('gateway rejection codes map to plain messages', () {
      expect(
        sekaliPayErrorMessage('MERCHANT_KYC_INCOMPLETE', 403),
        contains('Verifikasi akun pembayaran'),
      );
      expect(
        sekaliPayErrorMessage('PAYMENT_METHOD_NOT_ENABLED', 403),
        contains('belum aktif'),
      );
      expect(
        sekaliPayErrorMessage('AMOUNT_OUT_OF_RANGE', 400),
        contains('di luar batas'),
      );
      expect(
        sekaliPayErrorMessage('RATE_LIMIT_EXCEEDED', 429),
        contains('Terlalu banyak'),
      );
      expect(
        sekaliPayErrorMessage('VALIDATION_FAILED', 422),
        contains('belum lengkap'),
      );
      expect(
        sekaliPayErrorMessage('UNAUTHORIZED', 401),
        contains('Masuk ulang'),
      );
      expect(
        sekaliPayErrorMessage('SOMETHING_UNKNOWN', 400),
        contains('Coba lagi'),
      );
    });

    test('rejected creates throw the typed error, not unavailable', () async {
      final service = serviceWith(
        (_) async => http.Response(
          jsonEncode({'code': 'PAYMENT_METHOD_NOT_ENABLED'}),
          403,
        ),
      );
      await expectLater(
        service.createInvoice(
          plan: PlanId.starter,
          merchantRefId: 'RANPOS-STARTER-1-AB12',
          customerName: 'Pemilik',
          customerEmail: 'pemilik@contoh.id',
          customerPhone: '081200000000',
        ),
        throwsA(
          isA<SekaliPayError>().having(
            (e) => e.message,
            'message',
            contains('belum aktif'),
          ),
        ),
      );
    });
  });

  group('timeout retry', () {
    test(
      'one retry with the same body after a timeout',
      timeout: const Timeout(Duration(seconds: 90)),
      () async {
        var calls = 0;
        final bodies = <String>[];
        // The first answer hangs past the 30 second client timeout,
        // so the service retries once with the same body. The retry
        // is safe because the reference is the idempotency key.
        final service = SekaliPayService(
          client: MockClient((req) async {
            calls++;
            bodies.add(req.body);
            if (calls == 1) {
              await Future<void>.delayed(const Duration(seconds: 31));
            }
            return http.Response(jsonEncode(invoiceJson()), 200);
          }),
          functionUrl: functionUrl,
          anonKey: 'anon',
          accessToken: () => 'user-jwt',
        );
        final invoice = await service.createInvoice(
          plan: PlanId.starter,
          merchantRefId: 'RANPOS-STARTER-1-AB12',
          customerName: 'Pemilik',
          customerEmail: 'pemilik@contoh.id',
          customerPhone: '081200000000',
        );
        expect(calls, 2);
        expect(bodies[0], bodies[1]);
        expect(invoice.invoice, 'SPY1791446400K3QZ');
      },
    );
  });

  group('error mapping', () {
    test('an unknown gateway code is shown for diagnosis', () {
      final message = sekaliPayErrorMessage('SOME_NEW_CODE', 400);
      expect(message, contains('Pembayaran tidak bisa dibuat'));
      expect(message, contains('SOME_NEW_CODE'));
    });

    test('a validation failure keeps the plain data message', () {
      expect(
        sekaliPayErrorMessage('VALIDATION_FAILED', 400),
        contains('Data pembayaran belum lengkap'),
      );
    });

    test('a body without a code reports the HTTP status', () async {
      final service = serviceWith(
        (_) async => http.Response('<html>bad gateway</html>', 502),
      );
      await expectLater(
        service.createInvoice(
          plan: PlanId.starter,
          merchantRefId: 'RANPOS-STARTER-1-AB12',
          customerName: 'Pemilik',
          customerEmail: 'pemilik@contoh.id',
          customerPhone: '081200000000',
        ),
        throwsA(
          isA<SekaliPayError>().having(
            (e) => e.message,
            'message',
            allOf(contains('Pembayaran tidak bisa dibuat'), contains('502')),
          ),
        ),
      );
    });
  });

  group('status check', () {
    test('paid and completed both count as paid', () async {
      for (final status in ['paid', 'completed']) {
        final service = serviceWith(
          (_) async => http.Response(
            jsonEncode({
              'status': status,
              'invoice': 'SPY1',
              'total': 49075,
              'payment_link': 'https://sekalipay.com/payment/SPY1',
            }),
            200,
          ),
        );
        final result = await service.checkStatus('RANPOS-STARTER-1-AB12');
        expect(result.paid, isTrue);
        expect(result.status, status);
        expect(result.paymentLink, 'https://sekalipay.com/payment/SPY1');
      }
    });

    test('pending, canceled and failed count as unpaid', () async {
      for (final status in ['pending', 'canceled', 'failed']) {
        final service = serviceWith(
          (_) async => http.Response(
            jsonEncode({'status': status, 'invoice': 'SPY1'}),
            200,
          ),
        );
        final result = await service.checkStatus('RANPOS-STARTER-1-AB12');
        expect(result.paid, isFalse);
      }
    });

    test('unknown invoice is a plain error', () async {
      final service = serviceWith(
        (_) async =>
            http.Response(jsonEncode({'code': 'PAYMENT_NOT_FOUND'}), 404),
      );
      await expectLater(
        service.checkStatus('RANPOS-STARTER-1-AB12'),
        throwsA(
          isA<SekaliPayError>().having(
            (e) => e.message,
            'message',
            contains('tidak ditemukan'),
          ),
        ),
      );
    });
  });

  group('merchant reference', () {
    test('references are safe, unique, and carry the plan', () {
      final service = SekaliPayService(
        functionUrl: functionUrl,
        anonKey: 'anon',
      );
      final first = service.newMerchantRefId(PlanId.starter);
      final second = service.newMerchantRefId(PlanId.starter);
      final business = service.newMerchantRefId(PlanId.business);
      expect(first, isNot(second));
      for (final ref in [first, second, business]) {
        expect(ref, matches(RegExp(r'^[A-Za-z0-9_-]{1,191}$')));
      }
      expect(first, contains('STARTER'));
      expect(business, contains('BUSINESS'));
    });
  });

  group('caller authentication', () {
    test('sends the session token, not the anon key, as Bearer', () async {
      var authorization = '';
      var apikey = '';
      final service = serviceWith((req) async {
        authorization = req.headers['authorization'] ?? '';
        apikey = req.headers['apikey'] ?? '';
        return http.Response(jsonEncode(invoiceJson()), 200);
      });
      await service.createInvoice(
        plan: PlanId.starter,
        merchantRefId: 'RANPOS-STARTER-1-AB12',
        customerName: 'Pemilik',
        customerEmail: 'pemilik@contoh.id',
        customerPhone: '081200000000',
      );
      // The function verifies the caller against the Auth user
      // endpoint, which only accepts a user session token.
      expect(authorization, 'Bearer user-jwt');
      expect(apikey, 'anon');
    });

    test('a missing session is a session error with no request', () async {
      var calls = 0;
      final service = SekaliPayService(
        client: MockClient((_) async {
          calls++;
          return http.Response(jsonEncode(invoiceJson()), 200);
        }),
        functionUrl: functionUrl,
        anonKey: 'anon',
        accessToken: () => null,
      );
      await expectLater(
        service.createInvoice(
          plan: PlanId.starter,
          merchantRefId: 'RANPOS-STARTER-1-AB12',
          customerName: 'Pemilik',
          customerEmail: 'pemilik@contoh.id',
          customerPhone: '081200000000',
        ),
        throwsA(
          isA<SekaliPayError>().having(
            (e) => e.message,
            'message',
            contains('Sesi sudah berakhir'),
          ),
        ),
      );
      expect(calls, 0);
    });
  });
}
