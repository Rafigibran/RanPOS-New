import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/cart.dart';

void main() {
  group('paymentPartsError', () {
    test('empty parts are rejected', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [],
          hasCustomer: true,
          payRemainderAsDebt: true,
        ),
        isNotNull,
      );
    });

    test('a non-positive part is rejected', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [40000, 0],
          hasCustomer: true,
          payRemainderAsDebt: true,
        ),
        isNotNull,
      );
    });

    test('overpayment is rejected', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [30000, 25000],
          hasCustomer: true,
          payRemainderAsDebt: true,
        ),
        contains('melebihi'),
      );
    });

    test('a shortfall without a customer is rejected', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [40000],
          hasCustomer: false,
          payRemainderAsDebt: false,
        ),
        contains('pelanggan'),
      );
    });

    test(
      'a shortfall with a customer but no debt choice is rejected',
      () async {
        expect(
          paymentPartsError(
            total: 50000,
            parts: const [40000],
            hasCustomer: true,
            payRemainderAsDebt: false,
          ),
          contains('hutang'),
        );
      },
    );

    test('a shortfall with a customer and debt choice is allowed', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [40000],
          hasCustomer: true,
          payRemainderAsDebt: true,
        ),
        isNull,
      );
    });

    test('an exact payment is allowed', () {
      expect(
        paymentPartsError(
          total: 50000,
          parts: const [30000, 20000],
          hasCustomer: false,
          payRemainderAsDebt: false,
        ),
        isNull,
      );
    });
  });
}
