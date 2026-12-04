import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../core/cart.dart';
import '../core/permissions.dart';
import '../core/plans.dart';
import 'db.dart';

/// Fase 1 data service: suppliers, purchases, shifts, returns, promos,
/// held sales, staff, stock counts, plan enforcement and the sync
/// queue. The original Repository keeps owning orders, menu, customers
/// and reports. All money stays integer minor units.
class PosService {
  Future<Database> get _db async => RanDb.instance();

  Future<String?> getSetting(String key) async {
    final db = await _db;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _db;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setBusinessServicePercent(int percent) async {
    final db = await _db;
    await db.update(
      'business_profile',
      {'service_percent': percent},
      where: 'id = ?',
      whereArgs: ['main'],
    );
  }

  Future<PlanId> currentPlan() async =>
      planFromName(await getSetting('subscription_plan'));

  Future<PlanLimits> currentPlanLimits() async =>
      planLimits[await currentPlan()]!;

  Future<void> setPlan(PlanId plan) async =>
      setSetting('subscription_plan', plan.name);

  Future<int> activeProductCount() async {
    final db = await _db;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM menu_items WHERE is_active = 1',
          ),
        ) ??
        0;
  }

  Future<int> salesThisMonth() async {
    final db = await _db;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1).toUtc().toIso8601String();
    return Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM orders WHERE created_at >= ? AND order_status != 'cancelled'",
            [from],
          ),
        ) ??
        0;
  }

  Future<void> checkProductLimit() async {
    final plan = await currentPlanLimits();
    checkAddProduct(plan, await activeProductCount());
  }

  // ---- outlets ----
  Future<List<Map<String, dynamic>>> outlets() async =>
      (await _db).query('outlets', orderBy: 'name');

  Future<void> upsertOutlet(Map<String, dynamic> row) async {
    final plan = await currentPlanLimits();
    final existing = await outlets();
    final isNew = !existing.any((o) => o['id'] == row['id']);
    if (isNew && !canAddOutlet(plan, existing.length)) {
      throw PlanLimitException(
        'Paket ${plan.name} maksimal ${plan.maxOutlets} outlet. Upgrade ke BUSINESS untuk multi outlet.',
      );
    }
    await (await _db).insert(
      'outlets',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---- suppliers and purchases ----
  Future<List<Map<String, dynamic>>> suppliers() async =>
      (await _db).query('suppliers', orderBy: 'name');

  Future<void> upsertSupplier(Map<String, dynamic> row) async => (await _db)
      .insert('suppliers', row, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteSupplier(String id) async =>
      (await _db).delete('suppliers', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, dynamic>>> purchaseOrders() async =>
      (await _db).query('purchase_orders', orderBy: 'created_at DESC');

  Future<List<Map<String, dynamic>>> purchaseItems(String poId) async =>
      (await _db).query(
        'purchase_items',
        where: 'purchase_order_id = ?',
        whereArgs: [poId],
      );

  Future<String> createPurchaseOrder({
    required String supplierId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    final db = await _db;
    final id = newId();
    final now = DateTime.now();
    final prefix =
        'PO-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final last = await db.query(
      'purchase_orders',
      columns: ['number'],
      where: 'number LIKE ?',
      whereArgs: ['$prefix%'],
      orderBy: 'number DESC',
      limit: 1,
    );
    var seq = 1;
    if (last.isNotEmpty) {
      seq =
          (int.tryParse((last.first['number'] as String).split('-').last) ??
              0) +
          1;
    }
    final number = '$prefix-${seq.toString().padLeft(4, '0')}';
    var total = 0;
    for (final it in items) {
      total += (it['qty'] as int) * (it['cost_minor'] as int);
    }
    await db.transaction((txn) async {
      await txn.insert('purchase_orders', {
        'id': id,
        'number': number,
        'supplier_id': supplierId,
        'status': 'draft',
        'total_minor': total,
        'paid_minor': 0,
        'notes': notes ?? '',
        'created_at': nowIso(),
        'received_at': null,
      });
      for (final it in items) {
        await txn.insert('purchase_items', {
          'id': newId(),
          'purchase_order_id': id,
          'menu_item_id': it['menu_item_id'],
          'item_name': it['item_name'],
          'qty': it['qty'],
          'cost_minor': it['cost_minor'],
          'received_qty': 0,
        });
      }
    });
    return id;
  }

  Future<void> receivePurchaseOrder(String poId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final pos = await txn.query(
        'purchase_orders',
        where: 'id = ?',
        whereArgs: [poId],
      );
      if (pos.isEmpty || pos.first['status'] == 'received') return;
      final items = await txn.query(
        'purchase_items',
        where: 'purchase_order_id = ?',
        whereArgs: [poId],
      );
      for (final it in items) {
        final menuId = it['menu_item_id'] as String?;
        if (menuId == null) continue;
        final menu = await txn.query(
          'menu_items',
          where: 'id = ?',
          whereArgs: [menuId],
        );
        if (menu.isEmpty) continue;
        final stock = menu.first['stock_quantity'] as int;
        await txn.update(
          'menu_items',
          {
            'stock_quantity': stock + (it['qty'] as int),
            'cost_minor': it['cost_minor'],
          },
          where: 'id = ?',
          whereArgs: [menuId],
        );
        await txn.insert('stock_movements', {
          'id': newId(),
          'menu_item_id': menuId,
          'delta': it['qty'] as int,
          'reason': 'purchase_received',
          'order_id': poId,
          'created_at': nowIso(),
        });
        await txn.update(
          'purchase_items',
          {'received_qty': it['qty']},
          where: 'id = ?',
          whereArgs: [it['id']],
        );
      }
      await txn.update(
        'purchase_orders',
        {'status': 'received', 'received_at': nowIso()},
        where: 'id = ?',
        whereArgs: [poId],
      );
    });
  }

  Future<void> paySupplier(String supplierId, int amount, String poId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final pos = await txn.query(
        'purchase_orders',
        where: 'id = ?',
        whereArgs: [poId],
      );
      if (pos.isEmpty) return;
      final paid = (pos.first['paid_minor'] as int) + amount;
      final total = pos.first['total_minor'] as int;
      await txn.update(
        'purchase_orders',
        {
          'paid_minor': paid,
          'status': paid >= total ? 'paid' : 'partially_paid',
        },
        where: 'id = ?',
        whereArgs: [poId],
      );
      final sup = await txn.query(
        'suppliers',
        where: 'id = ?',
        whereArgs: [supplierId],
      );
      if (sup.isNotEmpty) {
        final debt = sup.first['debt_minor'] as int;
        await txn.update(
          'suppliers',
          {'debt_minor': debt - amount},
          where: 'id = ?',
          whereArgs: [supplierId],
        );
      }
    });
  }

  Future<void> recordSupplierDebt(String supplierId, int amount) async {
    final db = await _db;
    final sup = await db.query(
      'suppliers',
      where: 'id = ?',
      whereArgs: [supplierId],
    );
    if (sup.isEmpty) return;
    await db.update(
      'suppliers',
      {'debt_minor': (sup.first['debt_minor'] as int) + amount},
      where: 'id = ?',
      whereArgs: [supplierId],
    );
  }

  // ---- shifts and cash ----
  Future<Map<String, dynamic>?> openShift() async {
    final db = await _db;
    final rows = await db.query(
      'shifts',
      where: "status = 'open'",
      orderBy: 'opened_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<String> startShift({
    required String cashierName,
    required int openingCash,
    String? outletId,
  }) async {
    if (await openShift() != null) {
      throw Exception(
        'Masih ada shift yang terbuka. Tutup dulu shift tersebut.',
      );
    }
    final db = await _db;
    final id = newId();
    await db.insert('shifts', {
      'id': id,
      'cashier_name': cashierName,
      'outlet_id': outletId,
      'opened_at': nowIso(),
      'closed_at': null,
      'opening_cash_minor': openingCash,
      'counted_cash_minor': null,
      'expected_cash_minor': null,
      'difference_minor': null,
      'status': 'open',
      'notes': '',
    });
    return id;
  }

  Future<Map<String, dynamic>> closeShift({
    required String shiftId,
    required int countedCash,
  }) async {
    final db = await _db;
    final shifts = await db.query(
      'shifts',
      where: 'id = ?',
      whereArgs: [shiftId],
    );
    if (shifts.isEmpty) throw Exception('Shift tidak ditemukan.');
    final shift = shifts.first;
    final openedAt = shift['opened_at'] as String;
    final cashSales = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_minor),0) AS s FROM payments WHERE method IN ('cash','tunai') AND status='confirmed' AND paid_at >= ?",
      [openedAt],
    );
    final salesCash = (cashSales.first['s'] as int?) ?? 0;
    final moves = await db.rawQuery(
      'SELECT COALESCE(SUM(CASE WHEN kind=\'in\' THEN amount_minor ELSE -amount_minor END),0) AS s FROM cash_movements WHERE shift_id = ?',
      [shiftId],
    );
    final netMoves = (moves.first['s'] as int?) ?? 0;
    final expected =
        (shift['opening_cash_minor'] as int) + salesCash + netMoves;
    final difference = countedCash - expected;
    await db.update(
      'shifts',
      {
        'closed_at': nowIso(),
        'counted_cash_minor': countedCash,
        'expected_cash_minor': expected,
        'difference_minor': difference,
        'status': 'closed',
      },
      where: 'id = ?',
      whereArgs: [shiftId],
    );
    return {
      'expected': expected,
      'difference': difference,
      'salesCash': salesCash,
    };
  }

  Future<List<Map<String, dynamic>>> shiftHistory() async =>
      (await _db).query('shifts', orderBy: 'opened_at DESC', limit: 50);

  Future<void> addCashMovement({
    required String? shiftId,
    required String kind,
    required int amount,
    required String reason,
  }) async {
    await (await _db).insert('cash_movements', {
      'id': newId(),
      'shift_id': shiftId,
      'kind': kind,
      'amount_minor': amount,
      'reason': reason,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> cashMovements(String? shiftId) async {
    final db = await _db;
    if (shiftId == null) {
      return db.query('cash_movements', orderBy: 'created_at DESC', limit: 50);
    }
    return db.query(
      'cash_movements',
      where: 'shift_id = ?',
      whereArgs: [shiftId],
      orderBy: 'created_at DESC',
    );
  }

  // ---- returns ----
  Future<List<Map<String, dynamic>>> returns() async =>
      (await _db).query('returns', orderBy: 'created_at DESC', limit: 100);

  Future<String> createReturn({
    required String orderId,
    required List<Map<String, dynamic>> items,
    required String reason,
    required String refundMethod,
    required StaffRole role,
    String? approvedBy,
  }) async {
    if (!Permissions.canApproveReturn(role) && approvedBy == null) {
      throw Exception(
        'Retur butuh persetujuan Owner atau Manager. Minta persetujuan dulu.',
      );
    }
    final db = await _db;
    var total = 0;
    for (final it in items) {
      total += (it['qty'] as int) * (it['price_minor'] as int);
    }
    final id = newId();
    await db.transaction((txn) async {
      await txn.insert('returns', {
        'id': id,
        'order_id': orderId,
        'reason': reason,
        'total_minor': total,
        'refund_method': refundMethod,
        'approved_by': approvedBy ?? roleLabel(role),
        'status': 'completed',
        'created_at': nowIso(),
      });
      for (final it in items) {
        await txn.insert('return_items', {
          'id': newId(),
          'return_id': id,
          'menu_item_id': it['menu_item_id'],
          'item_name': it['item_name'],
          'qty': it['qty'],
          'price_minor': it['price_minor'],
        });
        final menuId = it['menu_item_id'] as String?;
        if (menuId != null) {
          final menu = await txn.query(
            'menu_items',
            where: 'id = ?',
            whereArgs: [menuId],
          );
          if (menu.isNotEmpty && menu.first['stock_tracking'] == 1) {
            await txn.update(
              'menu_items',
              {
                'stock_quantity':
                    (menu.first['stock_quantity'] as int) + (it['qty'] as int),
              },
              where: 'id = ?',
              whereArgs: [menuId],
            );
            await txn.insert('stock_movements', {
              'id': newId(),
              'menu_item_id': menuId,
              'delta': it['qty'] as int,
              'reason': 'return',
              'order_id': orderId,
              'created_at': nowIso(),
            });
          }
        }
      }
    });
    return id;
  }

  // ---- promos ----
  Future<List<Map<String, dynamic>>> promos() async =>
      (await _db).query('promos', orderBy: 'code');

  Future<void> upsertPromo(Map<String, dynamic> row) async => (await _db)
      .insert('promos', row, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deletePromo(String id) async =>
      (await _db).delete('promos', where: 'id = ?', whereArgs: [id]);

  Future<Map<String, dynamic>?> findPromo(String code) async {
    final db = await _db;
    final rows = await db.query(
      'promos',
      where: 'code = ? AND is_active = 1',
      whereArgs: [code.trim().toUpperCase()],
    );
    return rows.isEmpty ? null : rows.first;
  }

  int evaluatePromo(
    Map<String, dynamic> promo,
    int subtotal, {
    String? categoryId,
  }) {
    if ((promo['min_purchase_minor'] as int) > subtotal) return 0;
    if (promo['category_id'] != null &&
        categoryId != null &&
        promo['category_id'] != categoryId) {
      return 0;
    }
    final limit = promo['usage_limit'] as int?;
    if (limit != null && (promo['used_count'] as int) >= limit) return 0;
    final kind = promo['kind'] as String;
    if (kind == 'percent') {
      return (subtotal * (promo['value'] as int) + 50) ~/ 100;
    }
    final nominal = promo['value'] as int;
    return nominal > subtotal ? subtotal : nominal;
  }

  // ---- held sales ----
  Future<List<Map<String, dynamic>>> heldSales() async =>
      (await _db).query('held_sales', orderBy: 'created_at DESC');

  Future<String> holdSale(
    String cartJson, {
    String? customerId,
    String? note,
  }) async {
    final db = await _db;
    final id = newId();
    await db.insert('held_sales', {
      'id': id,
      'cart_json': cartJson,
      'customer_id': customerId,
      'note': note ?? '',
      'created_at': nowIso(),
    });
    return id;
  }

  Future<void> removeHeld(String id) async =>
      (await _db).delete('held_sales', where: 'id = ?', whereArgs: [id]);

  // ---- staff ----
  Future<List<Map<String, dynamic>>> staff() async =>
      (await _db).query('staff_users', orderBy: 'name');

  Future<void> upsertStaff(Map<String, dynamic> row) async {
    final plan = await currentPlanLimits();
    final existing = await staff();
    final isNew = !existing.any((s) => s['id'] == row['id']);
    if (isNew && !canAddAccount(plan, existing.length + 1)) {
      throw PlanLimitException(
        'Paket ${plan.name} maksimal ${plan.maxAccounts} akun. Upgrade paket untuk menambah karyawan.',
      );
    }
    await (await _db).insert(
      'staff_users',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  String hashPin(String pin, String salt) {
    var hash = 5381;
    final input = '$salt:$pin';
    for (var i = 0; i < input.length; i++) {
      hash = ((hash << 5) + hash + input.codeUnitAt(i)) & 0x7fffffff;
    }
    return hash.toRadixString(16);
  }

  // ---- stock counts and transfers ----
  Future<void> recordStockCount({
    required String itemId,
    required int countedQty,
    String? note,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      final menu = await txn.query(
        'menu_items',
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (menu.isEmpty) return;
      final systemQty = menu.first['stock_quantity'] as int;
      final variance = countedQty - systemQty;
      await txn.insert('stock_counts', {
        'id': newId(),
        'menu_item_id': itemId,
        'counted_qty': countedQty,
        'system_qty': systemQty,
        'variance': variance,
        'note': note ?? '',
        'created_at': nowIso(),
      });
      if (variance != 0) {
        await txn.update(
          'menu_items',
          {'stock_quantity': countedQty},
          where: 'id = ?',
          whereArgs: [itemId],
        );
        await txn.insert('stock_movements', {
          'id': newId(),
          'menu_item_id': itemId,
          'delta': variance,
          'reason': 'stock_opname',
          'order_id': null,
          'created_at': nowIso(),
        });
      }
    });
  }

  Future<List<Map<String, dynamic>>> stockCounts() async =>
      (await _db).query('stock_counts', orderBy: 'created_at DESC', limit: 100);

  Future<void> transferStock({
    required String itemId,
    required int qty,
    required String fromOutlet,
    required String toOutlet,
  }) async {
    final plan = await currentPlanLimits();
    if (!plan.multiOutlet) {
      throw PlanLimitException(
        'Transfer stok antar outlet hanya tersedia di paket BUSINESS.',
      );
    }
    final db = await _db;
    await db.transaction((txn) async {
      final menu = await txn.query(
        'menu_items',
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (menu.isEmpty) return;
      final stock = menu.first['stock_quantity'] as int;
      if (stock < qty) throw Exception('Stok tidak cukup untuk transfer.');
      await txn.update(
        'menu_items',
        {'stock_quantity': stock - qty},
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await txn.insert('stock_movements', {
        'id': newId(),
        'menu_item_id': itemId,
        'delta': -qty,
        'reason': 'transfer:$fromOutlet->$toOutlet',
        'order_id': null,
        'created_at': nowIso(),
      });
    });
  }

  Future<int> inventoryValue() async {
    final db = await _db;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(stock_quantity * cost_minor),0) AS v FROM menu_items WHERE is_active = 1',
    );
    return (rows.first['v'] as int?) ?? 0;
  }

  // ---- price history ----
  Future<void> recordPriceChange(
    String itemId,
    int oldPrice,
    int newPrice,
    String? changedBy,
  ) async {
    if (oldPrice == newPrice) return;
    await (await _db).insert('price_history', {
      'id': newId(),
      'menu_item_id': itemId,
      'old_price_minor': oldPrice,
      'new_price_minor': newPrice,
      'changed_by': changedBy,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> priceHistory(String itemId) async =>
      (await _db).query(
        'price_history',
        where: 'menu_item_id = ?',
        whereArgs: [itemId],
        orderBy: 'created_at DESC',
        limit: 20,
      );

  // ---- POS sale with discounts, service, split and partial ----
  Future<String> createSale({
    required List<Map<String, dynamic>> lines,
    required List<Map<String, dynamic>> payments,
    int transactionDiscountPercent = 0,
    int transactionDiscountMinor = 0,
    int taxPercent = 10,
    bool taxInclusive = false,
    int servicePercent = 0,
    int roundingStep = 1,
    String? customerId,
    String? tableId,
    String? note,
    String? cashierName,
    String? outletId,
  }) async {
    final plan = await currentPlanLimits();
    checkCreateSale(plan, await salesThisMonth());
    final allowNegative = (await getSetting('allow_negative_stock')) == 'true';
    final cartLines = lines
        .map(
          (l) => CartLine(
            itemId: l['id'] as String,
            name: l['name'] as String,
            unitPriceMinor:
                l['unit_price_minor'] as int? ?? l['price_minor'] as int,
            costMinor: l['cost_minor'] as int? ?? 0,
            qty: l['qty'] as int,
            lineDiscountMinor: l['line_discount_minor'] as int? ?? 0,
          ),
        )
        .toList();
    for (final l in lines) {
      if (l['stock_tracking'] == 1 && !allowNegative) {
        final stock = l['stock_quantity'] as int? ?? 0;
        if (stock < (l['qty'] as int)) {
          throw Exception('Stok ${l['name']} tidak cukup.');
        }
      }
    }
    final totals = calcSaleTotals(
      lines: cartLines,
      transactionDiscountPercent: transactionDiscountPercent,
      transactionDiscountMinor: transactionDiscountMinor,
      taxPercent: taxPercent,
      taxInclusive: taxInclusive,
      servicePercent: servicePercent,
      roundingStep: roundingStep,
    );
    final paid = payments.fold<int>(
      0,
      (a, p) => a + (p['amount_minor'] as int),
    );
    final db = await _db;
    final orderId = newId();
    final now = DateTime.now();
    final prefix =
        'RAN-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final last = await db.query(
      'orders',
      columns: ['display_number'],
      where: 'display_number LIKE ?',
      whereArgs: ['$prefix%'],
      orderBy: 'display_number DESC',
      limit: 1,
    );
    var seq = 1;
    if (last.isNotEmpty) {
      seq =
          (int.tryParse(
                (last.first['display_number'] as String).split('-').last,
              ) ??
              0) +
          1;
    }
    final display =
        'RAN-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${seq.toString().padLeft(4, '0')}';
    final payload = jsonEncode({
      'id': orderId,
      'display_number': display,
      'total_minor': totals.total,
      'created_at': nowIso(),
      'idempotency_key': orderId,
    });
    await db.transaction((txn) async {
      await txn.insert('orders', {
        'id': orderId,
        'display_number': display,
        'order_type': tableId != null ? 'dine_in' : 'takeaway',
        'customer_id': customerId,
        'table_id': tableId,
        'guest_count': 1,
        'order_status': 'completed',
        'payment_status': paid >= totals.total
            ? 'paid'
            : (paid > 0 ? 'partially_paid' : 'unpaid'),
        'notes': note ?? '',
        'subtotal_minor': totals.subtotal,
        'tax_minor': totals.tax,
        'total_minor': totals.total,
        'created_at': nowIso(),
        'updated_at': nowIso(),
        'cancel_reason': null,
        'service_minor': totals.service,
        'discount_minor': totals.lineDiscount + totals.transactionDiscount,
        'cashier_name': cashierName,
        'outlet_id': outletId,
        'sync_status': 'pending',
        'idempotency_key': orderId,
      });
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        final line = cartLines[i];
        await txn.insert('order_items', {
          'id': newId(),
          'order_id': orderId,
          'menu_item_id': line.itemId,
          'item_name': line.name,
          'price_minor': line.unitPriceMinor,
          'quantity': line.qty,
          'line_discount_minor': line.discount,
          'notes': l['note'] ?? '',
        });
        if (l['stock_tracking'] == 1) {
          final menu = await txn.query(
            'menu_items',
            where: 'id = ?',
            whereArgs: [line.itemId],
          );
          if (menu.isNotEmpty) {
            final stock = menu.first['stock_quantity'] as int;
            await txn.update(
              'menu_items',
              {'stock_quantity': stock - line.qty},
              where: 'id = ?',
              whereArgs: [line.itemId],
            );
            await txn.insert('stock_movements', {
              'id': newId(),
              'menu_item_id': line.itemId,
              'delta': -line.qty,
              'reason': 'sale',
              'order_id': orderId,
              'created_at': nowIso(),
            });
          }
        }
      }
      for (final pay in payments) {
        await txn.insert('payments', {
          'id': newId(),
          'order_id': orderId,
          'method': pay['method'],
          'amount_minor': pay['amount_minor'],
          'status': 'confirmed',
          'reference': pay['reference'],
          'paid_at': nowIso(),
        });
      }
      await txn.insert('sync_queue', {
        'id': newId(),
        'idempotency_key': orderId,
        'entity': 'sale',
        'entity_id': orderId,
        'payload_json': payload,
        'attempts': 0,
        'status': 'pending',
        'created_at': nowIso(),
        'last_error': null,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (customerId != null) {
        final cust = await txn.query(
          'customers',
          where: 'id = ?',
          whereArgs: [customerId],
        );
        if (cust.isNotEmpty) {
          final points =
              (cust.first['points'] as int) + (totals.total ~/ 10000);
          await txn.update(
            'customers',
            {'points': points},
            where: 'id = ?',
            whereArgs: [customerId],
          );
        }
      }
    });
    return orderId;
  }

  // ---- finance summary ----
  Future<Map<String, dynamic>> financeSummary({
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _db;
    final fromIso = from?.toUtc().toIso8601String();
    final toIso = to?.toUtc().toIso8601String();
    var where = "o.order_status != 'cancelled'";
    final args = <Object?>[];
    if (fromIso != null) {
      where += ' AND o.created_at >= ?';
      args.add(fromIso);
    }
    if (toIso != null) {
      where += ' AND o.created_at <= ?';
      args.add(toIso);
    }
    final sums = await db.rawQuery(
      'SELECT COALESCE(SUM(o.total_minor),0) AS revenue, COALESCE(SUM(o.discount_minor),0) AS discounts, COALESCE(SUM(o.tax_minor),0) AS tax, COUNT(*) AS orders, COALESCE(SUM(o.service_minor),0) AS service FROM orders o WHERE $where',
      args,
    );
    final cogsRows = await db.rawQuery('''
      SELECT COALESCE(SUM(oi.quantity * COALESCE(mi.cost_minor,0)),0) AS cogs,
             COALESCE(SUM(oi.quantity),0) AS items
      FROM order_items oi
      JOIN orders o ON o.id = oi.order_id
      LEFT JOIN menu_items mi ON mi.id = oi.menu_item_id
      WHERE $where
    ''', args);
    final ret = await db.rawQuery(
      'SELECT COALESCE(SUM(total_minor),0) AS v FROM returns WHERE 1=1 ${fromIso != null ? 'AND created_at >= ?' : ''} ${toIso != null ? 'AND created_at <= ?' : ''}',
      args,
    );
    final revenue = (sums.first['revenue'] as int?) ?? 0;
    final discounts = (sums.first['discounts'] as int?) ?? 0;
    final tax = (sums.first['tax'] as int?) ?? 0;
    final cogs = (cogsRows.first['cogs'] as int?) ?? 0;
    final gross = revenue - cogs;
    final net = gross - discounts;
    return {
      'revenue': revenue,
      'cogs': cogs,
      'gross': gross,
      'discounts': discounts,
      'tax': tax,
      'service': (sums.first['service'] as int?) ?? 0,
      'net': net,
      'orders': (sums.first['orders'] as int?) ?? 0,
      'items': (cogsRows.first['items'] as int?) ?? 0,
      'returns': (ret.first['v'] as int?) ?? 0,
    };
  }

  // ---- sync queue ----
  Future<List<Map<String, dynamic>>> syncQueue() async =>
      (await _db).query('sync_queue', orderBy: 'created_at DESC', limit: 100);

  Future<void> enqueueSync(
    String key,
    String entity,
    String entityId,
    String payloadJson,
  ) async {
    await (await _db).insert('sync_queue', {
      'id': newId(),
      'idempotency_key': key,
      'entity': entity,
      'entity_id': entityId,
      'payload_json': payloadJson,
      'attempts': 0,
      'status': 'pending',
      'created_at': nowIso(),
      'last_error': null,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> markSyncDone(String key) async {
    final db = await _db;
    await db.delete(
      'sync_queue',
      where: 'idempotency_key = ?',
      whereArgs: [key],
    );
  }

  Future<void> markSyncFailed(String key, String error) async {
    final db = await _db;
    await db.update(
      'sync_queue',
      {'status': 'failed', 'last_error': error},
      where: 'idempotency_key = ?',
      whereArgs: [key],
    );
    final rows = await db.query(
      'sync_queue',
      where: 'idempotency_key = ?',
      whereArgs: [key],
    );
    if (rows.isNotEmpty) {
      await db.update(
        'sync_queue',
        {'attempts': (rows.first['attempts'] as int) + 1},
        where: 'idempotency_key = ?',
        whereArgs: [key],
      );
    }
  }
}
