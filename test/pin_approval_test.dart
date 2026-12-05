import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/auth_logic.dart';
import 'package:ranpos/data/auth_service.dart';
import 'package:ranpos/data/memory_store.dart';

/// PIN approvals now that the app has no login: the PIN is only
/// asked when an Owner or Manager must approve a discount, a
/// cancellation, or a return. Staff rows carry no email and no
/// password anymore.
void main() {
  Future<AuthService> seededService() async {
    final store = MemoryStore();
    Future<void> staff(
      String id,
      String name,
      String role, {
      String? pin,
      int active = 1,
    }) async {
      await store.insert('staff_users', {
        'id': id,
        'name': name,
        'role': role,
        'pin_hash': pin == null ? null : hashCredentialHex(pin, id),
        'outlet_id': null,
        'is_active': active,
        'created_at': '2026-12-05T00:00:00.000',
      });
    }

    await staff('owner-1', 'Pemilik', 'owner', pin: '1234');
    await staff('manager-1', 'Manager', 'manager', pin: '2345');
    await staff('cashier-1', 'Kasir', 'cashier', pin: '3456');
    await staff('owner-nopin', 'Pemilik Tanpa PIN', 'owner');
    await staff(
      'owner-off',
      'Pemilik Nonaktif',
      'owner',
      pin: '4567',
      active: 0,
    );
    return AuthService(store: store);
  }

  group('PIN approval', () {
    test('an owner PIN approves and returns the owner name', () async {
      final service = await seededService();
      expect(await service.verifyApproverPin('1234'), 'Pemilik');
    });

    test('a manager PIN approves', () async {
      final service = await seededService();
      expect(await service.verifyApproverPin('2345'), 'Manager');
    });

    test('a cashier PIN never approves', () async {
      final service = await seededService();
      expect(await service.verifyApproverPin('3456'), isNull);
    });

    test('an inactive owner PIN never approves', () async {
      final service = await seededService();
      expect(await service.verifyApproverPin('4567'), isNull);
    });

    test('a wrong PIN approves nobody', () async {
      final service = await seededService();
      expect(await service.verifyApproverPin('0000'), isNull);
      expect(await service.verifyApproverPin(''), isNull);
    });
  });

  group('approver PIN presence', () {
    test('no staff means no approver PIN', () async {
      final service = AuthService(store: MemoryStore());
      expect(await service.hasApproverPin(), isFalse);
    });

    test('only a cashier PIN means no approver PIN', () async {
      final store = MemoryStore();
      await store.insert('staff_users', {
        'id': 'c1',
        'name': 'Kasir',
        'role': 'cashier',
        'pin_hash': hashCredentialHex('3456', 'c1'),
        'is_active': 1,
      });
      expect(await AuthService(store: store).hasApproverPin(), isFalse);
    });

    test('an owner PIN means approval protection is on', () async {
      final service = await seededService();
      expect(await service.hasApproverPin(), isTrue);
    });
  });

  group('no login remains', () {
    test('the login screen and the remembered email are gone', () {
      expect(File('lib/ui/screens/login.dart').existsSync(), isFalse);
      expect(File('lib/core/remembered_email.dart').existsSync(), isFalse);
    });

    test('the app opens straight to the cashier shell', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(
        main,
        contains('home: showSetup ? const SetupPage() : const ShellPage()'),
      );
      expect(main, contains('needsSetup: bizName.isEmpty'));
      expect(main, isNot(contains('AuthGate')));
      expect(main, isNot(contains('LoginPage')));
    });

    test('the staff screen asks for no email and no password', () {
      final staff = File('lib/ui/screens/staff.dart').readAsStringSync();
      expect(staff, isNot(contains("labelText: 'Email'")));
      expect(staff, isNot(contains('Kata sandi')));
      expect(staff, isNot(contains('password_hash')));
      expect(staff, contains('PIN persetujuan'));
    });
  });
}
