import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/auth_logic.dart';
import 'package:ranpos/core/cart.dart';
import 'package:ranpos/core/permissions.dart';
import 'package:ranpos/core/plain_text.dart';
import 'package:ranpos/core/plans.dart';
import 'package:ranpos/data/pos_service.dart';

void main() {
  group('login lockout', () {
    final now = DateTime(2026, 12, 4, 15, 0);
    test('four failures do not lock the account', () {
      expect(isLockedOut(4, now.add(const Duration(minutes: 5)), now), isFalse);
    });
    test('five failures lock the account until the lock expires', () {
      final until = now.add(lockoutDuration);
      expect(isLockedOut(5, until, now), isTrue);
      expect(
        isLockedOut(5, until, until.add(const Duration(seconds: 1))),
        isFalse,
      );
    });
    test('lockout message uses plain Indonesian with remaining time', () {
      final msg = lockoutMessage(now.add(const Duration(minutes: 3)), now);
      expect(msg, contains('Akun terkunci'));
      expect(msg, contains('3 menit'));
      expect(
        lockoutRemaining(now.add(const Duration(seconds: 45)), now).inSeconds,
        45,
      );
    });
    test('PIN and password rules', () {
      expect(isValidPin('1234'), isTrue);
      expect(isValidPin('123456'), isTrue);
      expect(isValidPin('123'), isFalse);
      expect(isValidPin('12a4'), isFalse);
      expect(isValidPassword('rahasia'), isTrue);
      expect(isValidPassword('12345'), isFalse);
    });
    test('credential hash is deterministic and salted', () {
      expect(
        hashCredentialHex('1234', 'salt-a'),
        hashCredentialHex('1234', 'salt-a'),
      );
      expect(
        hashCredentialHex('1234', 'salt-a'),
        isNot(hashCredentialHex('1234', 'salt-b')),
      );
      expect(
        hashCredentialHex('1234', 'salt-a'),
        isNot(hashCredentialHex('4321', 'salt-a')),
      );
    });
  });

  group('role permissions and approval', () {
    test('cashier cannot view cost or finance and cannot approve', () {
      const role = StaffRole.cashier;
      expect(Permissions.canViewCost(role), isFalse);
      expect(Permissions.canViewFinance(role), isFalse);
      expect(Permissions.canApproveDiscount(role), isFalse);
      expect(Permissions.canApproveReturn(role), isFalse);
      expect(Permissions.canVoidSale(role), isFalse);
      expect(Permissions.canEditPrice(role), isFalse);
      expect(Permissions.canSell(role), isTrue);
    });
    test('manager can approve but cannot manage staff', () {
      const role = StaffRole.manager;
      expect(Permissions.canApproveDiscount(role), isTrue);
      expect(Permissions.canApproveReturn(role), isTrue);
      expect(Permissions.canViewCost(role), isTrue);
      expect(Permissions.canManageStaff(role), isFalse);
    });
    test('owner can do everything, inventory staff cannot sell', () {
      expect(Permissions.canManageStaff(StaffRole.owner), isTrue);
      expect(Permissions.canSell(StaffRole.stockKeeper), isFalse);
      expect(Permissions.canManageStock(StaffRole.stockKeeper), isTrue);
    });
    test('discount approval thresholds', () {
      expect(
        discountNeedsApproval(
          percent: 20,
          nominalMinor: 0,
          subtotalMinor: 100000,
        ),
        isFalse,
      );
      expect(
        discountNeedsApproval(
          percent: 21,
          nominalMinor: 0,
          subtotalMinor: 100000,
        ),
        isTrue,
      );
      expect(
        discountNeedsApproval(
          percent: 0,
          nominalMinor: 21000,
          subtotalMinor: 100000,
        ),
        isTrue,
      );
      expect(
        discountNeedsApproval(
          percent: 0,
          nominalMinor: 10000,
          subtotalMinor: 100000,
        ),
        isFalse,
      );
      expect(
        discountNeedsApproval(
          percent: 0,
          nominalMinor: 60000,
          subtotalMinor: 0,
        ),
        isTrue,
      );
    });
  });

  group('plan gates', () {
    test(
      'FREE limits: 50 products, 100 sales, 1 account, 1 outlet, no bluetooth',
      () {
        final free = planLimits[PlanId.free]!;
        expect(free.maxProducts, 50);
        expect(free.maxTransactionsPerMonth, 100);
        expect(free.maxAccounts, 1);
        expect(free.maxOutlets, 1);
        expect(free.bluetoothPrinting, isFalse);
        expect(canAddProduct(free, 49), isTrue);
        expect(canAddProduct(free, 50), isFalse);
        expect(canCreateSale(free, 99), isTrue);
        expect(canCreateSale(free, 100), isFalse);
        expect(canAddAccount(free, 0), isTrue);
        expect(canAddAccount(free, 1), isFalse);
        expect(canAddOutlet(free, 1), isFalse);
      },
    );
    test(
      'STARTER allows bluetooth and 2 accounts, BUSINESS is the top tier',
      () {
        final starter = planLimits[PlanId.starter]!;
        final business = planLimits[PlanId.business]!;
        expect(starter.bluetoothPrinting, isTrue);
        expect(starter.maxAccounts, 2);
        expect(starter.maxProducts, 1000);
        expect(business.maxAccounts, 15);
        expect(business.maxOutlets, 3);
        expect(business.maxProducts, 15000);
        expect(starter.atLeast(PlanId.free), isTrue);
        expect(starter.atLeast(PlanId.business), isFalse);
        expect(business.atLeast(PlanId.starter), isTrue);
        expect(planLimits[PlanId.free]!.atLeast(PlanId.starter), isFalse);
      },
    );
    test('plan limit exceptions carry plain upgrade messages', () {
      expect(
        () => checkAddProduct(planLimits[PlanId.free]!, 50),
        throwsA(isA<PlanLimitException>()),
      );
      expect(
        () => checkCreateSale(planLimits[PlanId.free]!, 100),
        throwsA(isA<PlanLimitException>()),
      );
    });
  });

  group('effective price, promo and voucher math', () {
    test('quantity tier wins when the minimum is met', () {
      const tiers =
          '[{"min_qty":5,"price_minor":9000},{"min_qty":10,"price_minor":8000}]';
      expect(
        effectiveUnitPrice(basePriceMinor: 10000, qty: 3, qtyPriceJson: tiers),
        10000,
      );
      expect(
        effectiveUnitPrice(basePriceMinor: 10000, qty: 5, qtyPriceJson: tiers),
        9000,
      );
      expect(
        effectiveUnitPrice(basePriceMinor: 10000, qty: 12, qtyPriceJson: tiers),
        8000,
      );
    });
    test(
      'customer group price beats tiers, bad tier data falls back to base',
      () {
        expect(
          effectiveUnitPrice(
            basePriceMinor: 10000,
            qty: 12,
            qtyPriceJson: '[{"min_qty":5,"price_minor":9000}]',
            customerGroupPriceMinor: 7500,
          ),
          7500,
        );
        expect(
          effectiveUnitPrice(
            basePriceMinor: 10000,
            qty: 5,
            qtyPriceJson: 'rusak',
          ),
          10000,
        );
      },
    );
    test('extra discount from promo and voucher reduces the total', () {
      const lines = [
        CartLine(itemId: 'a', name: 'Kopi', unitPriceMinor: 20000, qty: 2),
      ];
      final plain = calcSaleTotals(lines: lines, taxPercent: 0);
      final discounted = calcSaleTotals(
        lines: lines,
        taxPercent: 0,
        extraDiscountMinor: 10000,
      );
      expect(plain.total, 40000);
      expect(discounted.total, 30000);
      expect(discounted.extraDiscount, 10000);
    });
    test('promo period and usage limit gate evaluatePromo', () {
      final pos = PosService();
      final now = DateTime.now();
      final active = {
        'kind': 'percent',
        'value': 10,
        'min_purchase_minor': 0,
        'category_id': null,
        'usage_limit': null,
        'used_count': 0,
        'is_active': 1,
        'starts_at': now.subtract(const Duration(days: 1)).toIso8601String(),
        'ends_at': now.add(const Duration(days: 1)).toIso8601String(),
      };
      expect(pos.evaluatePromo(active, 100000), 10000);
      final future = Map<String, dynamic>.of(active)
        ..['starts_at'] = now.add(const Duration(days: 1)).toIso8601String();
      expect(pos.evaluatePromo(future, 100000), 0);
      final usedUp = Map<String, dynamic>.of(active)
        ..['usage_limit'] = 1
        ..['used_count'] = 1;
      expect(pos.evaluatePromo(usedUp, 100000), 0);
      final inactive = Map<String, dynamic>.of(active)..['is_active'] = 0;
      expect(pos.evaluatePromo(inactive, 100000), 0);
    });
    test('BOGO gives every second unit free', () {
      final pos = PosService();
      expect(
        pos.bogoDiscount([
          {'qty': 3, 'unit_price_minor': 10000},
          {'qty': 1, 'unit_price_minor': 5000},
        ]),
        10000,
      );
    });
    test('voucher value is capped at the subtotal and respects expiry', () {
      final pos = PosService();
      final now = DateTime(2026, 12, 4);
      final voucher = {
        'kind': 'nominal',
        'value': 10000,
        'min_purchase_minor': 0,
        'usage_limit': null,
        'used_count': 0,
        'expires_at': '',
      };
      expect(pos.voucherValue(voucher, 40000, now), 10000);
      expect(pos.voucherValue(voucher, 5000, now), 5000);
      final expired = Map<String, dynamic>.of(voucher)
        ..['expires_at'] = '2026-01-01T00:00:00.000Z';
      expect(pos.voucherValue(expired, 40000, now), 0);
    });
  });

  group('plain user messages', () {
    test('technical errors become short Indonesian sentences', () {
      expect(cleanUserMessage(Exception('socket error')), contains('internet'));
      expect(
        cleanUserMessage('Exception: database locked'),
        isNot(contains('Exception')),
      );
      expect(cleanUserMessage('Batas paket tercapai'), contains('Batas paket'));
    });
    test('no banned jargon in UI string literals', () {
      final banned = [
        'edge function',
        'supabase',
        'github',
        'dart-define',
        'idempotency',
        'sync_status',
        'sakurupiah',
        'sekalipay',
        'platformexception',
        'sqflite',
        'fase 1',
        'stub',
      ];
      final singleQuoted = RegExp(r"'([^']*)'");
      final doubleQuoted = RegExp(r'"([^"]*)"');
      final hits = <String>[];
      final roots = [
        Directory('lib/ui'),
        File('lib/core/l10n.dart'),
        File('lib/main.dart'),
      ];
      final files = <File>[];
      for (final root in roots) {
        if (root is Directory) {
          files.addAll(root.listSync(recursive: true).whereType<File>());
        } else if (root is File) {
          files.add(root);
        }
      }
      for (final file in files) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final trimmed = line.trimLeft();
          if (trimmed.startsWith('//') || trimmed.startsWith('import ')) {
            continue;
          }
          final texts = [
            for (final m in singleQuoted.allMatches(line)) m.group(1) ?? '',
            for (final m in doubleQuoted.allMatches(line)) m.group(1) ?? '',
          ];
          for (final rawText in texts) {
            final text = rawText.toLowerCase();
            for (final word in banned) {
              if (word == 'rls') continue;
              if (text.contains(word)) {
                hits.add('${file.path}:${i + 1}: $word in "$text"');
              }
            }
            if (RegExp(r'\brls\b').hasMatch(text)) {
              hits.add('${file.path}:${i + 1}: rls in "$text"');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });
}
