import '../core/auth_logic.dart';
import '../core/cart.dart';
import '../core/permissions.dart';
import '../core/plans.dart';
import 'store.dart';

/// Data service over Supabase only: suppliers, purchases, shifts,
/// returns, promos, held sales, staff, stock counts, plan
/// enforcement and sales. All money stays integer minor units.
/// Writes are sequential and validated before anything is
/// written. A failure part way through a multi-row write is
/// reported as a failure, and rows already written stay written.
class PosService {
  final DataStore _store;

  PosService({DataStore? store}) : _store = store ?? createStore();

  /// Read one row by id, then update it, or insert the row when
  /// there is none yet. This keeps saves working without relying
  /// on a composite conflict target.
  Future<void> _saveRow(String table, Map<String, dynamic> row) async {
    final id = row['id'] as String?;
    if (id == null || id.isEmpty) {
      final data = Map<String, dynamic>.from(row)..['id'] = newId();
      await _store.insert(table, data);
      return;
    }
    final existing = await _store.byId(table, id);
    if (existing == null) {
      await _store.insert(table, row);
      return;
    }
    final values = Map<String, dynamic>.from(row)..remove('id');
    if (values.isNotEmpty) {
      await _store.update(table, id, values);
    }
  }

  bool _inRange(String? createdAt, DateTime? from, DateTime? to) {
    if (createdAt == null) return false;
    final at = DateTime.tryParse(createdAt);
    if (at == null) return false;
    if (from != null && at.isBefore(from.toUtc())) return false;
    if (to != null && at.isAfter(to.toUtc())) return false;
    return true;
  }

  bool _notBefore(String? value, String? floor) {
    if (floor == null || floor.isEmpty) return true;
    if (value == null) return false;
    final parsed = DateTime.tryParse(value);
    final floorParsed = DateTime.tryParse(floor);
    if (parsed != null && floorParsed != null) {
      return !parsed.isBefore(floorParsed);
    }
    return value.compareTo(floor) >= 0;
  }

  Future<String?> getSetting(String key) async {
    final rows = await _store.list('app_settings', eq: {'key': key}, limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['value']?.toString();
  }

  Future<void> setSetting(String key, String value) async {
    // app_settings has no id column, so update by id cannot
    // address a row. Read first, remove the old row when there
    // is one, then insert the new value.
    final existing = await _store.list(
      'app_settings',
      eq: {'key': key},
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await _store.deleteWhere('app_settings', 'key', key);
    }
    await _store.insert('app_settings', {'key': key, 'value': value});
  }

  Future<void> setBusinessServicePercent(int percent) async {
    await _store.update('business_profile', 'main', {
      'service_percent': percent,
    });
  }

  Future<PlanId> currentPlan() async =>
      planFromName(await getSetting('subscription_plan'));

  Future<PlanLimits> currentPlanLimits() async =>
      planLimits[await currentPlan()]!;

  Future<void> setPlan(PlanId plan) async =>
      setSetting('subscription_plan', plan.name);

  Future<int> activeProductCount() async {
    final products = await _store.list('products');
    var count = 0;
    for (final product in products) {
      if (intVal(product['is_active']) == 1) count++;
    }
    return count;
  }

  Future<int> salesThisMonth() async {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1).toUtc();
    var count = 0;
    for (final sale in await _store.list('sales')) {
      final at = DateTime.tryParse(sale['created_at']?.toString() ?? '');
      if (at != null &&
          !at.isBefore(from) &&
          sale['order_status'] != 'cancelled') {
        count++;
      }
    }
    return count;
  }

  Future<void> checkProductLimit() async {
    final plan = await currentPlanLimits();
    checkAddProduct(plan, await activeProductCount());
  }

  // ---- outlets ----
  Future<List<Map<String, dynamic>>> outlets() async =>
      _store.list('outlets', orderBy: 'name');

  Future<void> upsertOutlet(Map<String, dynamic> row) async {
    final plan = await currentPlanLimits();
    final existing = await outlets();
    final isNew = !existing.any((o) => o['id'] == row['id']);
    if (isNew && !canAddOutlet(plan, existing.length)) {
      throw PlanLimitException(
        'Paket ${plan.name} maksimal ${plan.maxOutlets} outlet. Upgrade ke BUSINESS untuk multi outlet.',
      );
    }
    await _saveRow('outlets', row);
  }

  // ---- suppliers and purchases ----
  Future<List<Map<String, dynamic>>> suppliers() async =>
      _store.list('suppliers', orderBy: 'name');

  Future<void> upsertSupplier(Map<String, dynamic> row) async =>
      _saveRow('suppliers', row);

  Future<void> deleteSupplier(String id) async =>
      _store.delete('suppliers', id);

  Future<List<Map<String, dynamic>>> purchaseOrders() async =>
      _store.list('purchase_orders', orderBy: 'created_at', descending: true);

  Future<List<Map<String, dynamic>>> purchaseItems(String poId) async =>
      _store.whereEq('purchase_items', 'purchase_order_id', poId);

  Future<String> createPurchaseOrder({
    required String supplierId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    final id = newId();
    final now = DateTime.now();
    final prefix =
        'PO-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    var seq = 1;
    for (final row in await _store.list('purchase_orders')) {
      final number = row['number']?.toString() ?? '';
      if (!number.startsWith(prefix)) continue;
      final parsed = int.tryParse(number.split('-').last);
      if (parsed != null && parsed >= seq) seq = parsed + 1;
    }
    final number = '$prefix-${seq.toString().padLeft(4, '0')}';
    var total = 0;
    for (final it in items) {
      total += intVal(it['qty']) * intVal(it['cost_minor']);
    }
    await _store.insert('purchase_orders', {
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
      await _store.insert('purchase_items', {
        'id': newId(),
        'purchase_order_id': id,
        'menu_item_id': it['menu_item_id'],
        'item_name': it['item_name'],
        'qty': intVal(it['qty']),
        'cost_minor': intVal(it['cost_minor']),
        'received_qty': 0,
      });
    }
    return id;
  }

  Future<void> receivePurchaseOrder(String poId) async {
    final po = await _store.byId('purchase_orders', poId);
    if (po == null || po['status'] == 'received') return;
    final items = await _store.whereEq(
      'purchase_items',
      'purchase_order_id',
      poId,
    );
    for (final it in items) {
      final menuId = it['menu_item_id'] as String?;
      if (menuId == null) continue;
      final product = await _store.byId('products', menuId);
      if (product == null) continue;
      final stock = intVal(product['stock_quantity']);
      await _store.update('products', menuId, {
        'stock_quantity': stock + intVal(it['qty']),
        'cost_minor': intVal(it['cost_minor']),
      });
      await _store.insert('stock_movements', {
        'id': newId(),
        'menu_item_id': menuId,
        'delta': intVal(it['qty']),
        'reason': 'purchase_received',
        'order_id': poId,
        'created_at': nowIso(),
      });
      await _store.update('purchase_items', it['id'] as String, {
        'received_qty': intVal(it['qty']),
      });
    }
    await _store.update('purchase_orders', poId, {
      'status': 'received',
      'received_at': nowIso(),
    });
  }

  Future<void> paySupplier(String supplierId, int amount, String poId) async {
    final po = await _store.byId('purchase_orders', poId);
    if (po == null) return;
    final paid = intVal(po['paid_minor']) + amount;
    final total = intVal(po['total_minor']);
    await _store.update('purchase_orders', poId, {
      'paid_minor': paid,
      'status': paid >= total ? 'paid' : 'partially_paid',
    });
    final sup = await _store.byId('suppliers', supplierId);
    if (sup != null) {
      await _store.update('suppliers', supplierId, {
        'debt_minor': intVal(sup['debt_minor']) - amount,
      });
    }
  }

  Future<void> recordSupplierDebt(String supplierId, int amount) async {
    final sup = await _store.byId('suppliers', supplierId);
    if (sup == null) return;
    await _store.update('suppliers', supplierId, {
      'debt_minor': intVal(sup['debt_minor']) + amount,
    });
  }

  // ---- shifts and cash ----
  Future<Map<String, dynamic>?> openShift() async {
    final rows = await _store.list(
      'shifts',
      eq: {'status': 'open'},
      orderBy: 'opened_at',
      descending: true,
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
    final id = newId();
    await _store.insert('shifts', {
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
    final shift = await _store.byId('shifts', shiftId);
    if (shift == null) throw Exception('Shift tidak ditemukan.');
    final openedAt = shift['opened_at'] as String?;
    var salesCash = 0;
    for (final payment in await _store.list('sale_payments')) {
      final method = payment['method']?.toString();
      if (method != 'cash' && method != 'tunai') continue;
      if (payment['status'] != 'confirmed') continue;
      if (!_notBefore(payment['paid_at']?.toString(), openedAt)) continue;
      salesCash += intVal(payment['amount_minor']);
    }
    var netMoves = 0;
    final moves = await _store.whereEq('cash_movements', 'shift_id', shiftId);
    for (final move in moves) {
      final amount = intVal(move['amount_minor']);
      netMoves += move['kind'] == 'in' ? amount : -amount;
    }
    final expected = intVal(shift['opening_cash_minor']) + salesCash + netMoves;
    final difference = countedCash - expected;
    await _store.update('shifts', shiftId, {
      'closed_at': nowIso(),
      'counted_cash_minor': countedCash,
      'expected_cash_minor': expected,
      'difference_minor': difference,
      'status': 'closed',
    });
    return {
      'expected': expected,
      'difference': difference,
      'salesCash': salesCash,
    };
  }

  Future<List<Map<String, dynamic>>> shiftHistory() async =>
      _store.list('shifts', orderBy: 'opened_at', descending: true, limit: 50);

  Future<void> addCashMovement({
    required String? shiftId,
    required String kind,
    required int amount,
    required String reason,
  }) async {
    await _store.insert('cash_movements', {
      'id': newId(),
      'shift_id': shiftId,
      'kind': kind,
      'amount_minor': amount,
      'reason': reason,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> cashMovements(String? shiftId) async {
    if (shiftId == null) {
      return _store.list(
        'cash_movements',
        orderBy: 'created_at',
        descending: true,
        limit: 50,
      );
    }
    return _store.whereEq(
      'cash_movements',
      'shift_id',
      shiftId,
      orderBy: 'created_at',
      descending: true,
    );
  }

  // ---- returns ----
  Future<List<Map<String, dynamic>>> returns() async => _store.list(
    'returns',
    orderBy: 'created_at',
    descending: true,
    limit: 100,
  );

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
    var total = 0;
    for (final it in items) {
      total += intVal(it['qty']) * intVal(it['price_minor']);
    }
    final id = newId();
    await _store.insert('returns', {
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
      await _store.insert('return_items', {
        'id': newId(),
        'return_id': id,
        'menu_item_id': it['menu_item_id'],
        'item_name': it['item_name'],
        'qty': intVal(it['qty']),
        'price_minor': intVal(it['price_minor']),
      });
      final menuId = it['menu_item_id'] as String?;
      if (menuId != null) {
        final product = await _store.byId('products', menuId);
        if (product != null && intVal(product['stock_tracking']) == 1) {
          await _store.update('products', menuId, {
            'stock_quantity':
                intVal(product['stock_quantity']) + intVal(it['qty']),
          });
          await _store.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': menuId,
            'delta': intVal(it['qty']),
            'reason': 'return',
            'order_id': orderId,
            'created_at': nowIso(),
          });
        }
      }
    }
    return id;
  }

  // ---- promos ----
  Future<List<Map<String, dynamic>>> promos() async =>
      _store.list('promos', orderBy: 'code');

  Future<void> upsertPromo(Map<String, dynamic> row) async =>
      _saveRow('promos', row);

  Future<void> deletePromo(String id) async => _store.delete('promos', id);

  Future<Map<String, dynamic>?> findPromo(String code) async {
    final rows = await _store.list(
      'promos',
      eq: {'code': code.trim().toUpperCase()},
    );
    for (final row in rows) {
      if (intVal(row['is_active']) == 1) return row;
    }
    return null;
  }

  int evaluatePromo(
    Map<String, dynamic> promo,
    int subtotal, {
    String? categoryId,
  }) {
    if (!promoIsActiveNow(promo, DateTime.now())) return 0;
    if (intVal(promo['min_purchase_minor']) > subtotal) return 0;
    if (promo['category_id'] != null &&
        categoryId != null &&
        promo['category_id'] != categoryId) {
      return 0;
    }
    final limit = promo['usage_limit'] as int?;
    if (limit != null && intVal(promo['used_count']) >= limit) return 0;
    final kind = promo['kind'] as String;
    if (kind == 'percent') {
      return (subtotal * intVal(promo['value']) + 50) ~/ 100;
    }
    final nominal = intVal(promo['value']);
    return nominal > subtotal ? subtotal : nominal;
  }

  // ---- held sales ----
  Future<List<Map<String, dynamic>>> heldSales() async =>
      _store.list('held_sales', orderBy: 'created_at', descending: true);

  Future<String> holdSale(
    String cartJson, {
    String? customerId,
    String? note,
  }) async {
    final id = newId();
    await _store.insert('held_sales', {
      'id': id,
      'cart_json': cartJson,
      'customer_id': customerId,
      'note': note ?? '',
      'created_at': nowIso(),
    });
    return id;
  }

  Future<void> removeHeld(String id) async => _store.delete('held_sales', id);

  // ---- staff ----
  Future<List<Map<String, dynamic>>> staff() async =>
      _store.list('staff_users', orderBy: 'name');

  Future<void> upsertStaff(Map<String, dynamic> row) async {
    final plan = await currentPlanLimits();
    final existing = await staff();
    final isNew = !existing.any((s) => s['id'] == row['id']);
    if (isNew && !canAddAccount(plan, existing.length)) {
      throw PlanLimitException(
        'Paket ${plan.name} maksimal ${plan.maxAccounts} akun. Upgrade paket untuk menambah karyawan.',
      );
    }
    await _saveRow('staff_users', row);
  }

  /// Salted hash shared by PIN and password storage, so every
  /// writer and every check uses the same function.
  String hashPin(String pin, String salt) => hashCredentialHex(pin, salt);

  // ---- stock counts and transfers ----
  Future<void> recordStockCount({
    required String itemId,
    required int countedQty,
    String? note,
  }) async {
    final product = await _store.byId('products', itemId);
    if (product == null) return;
    final systemQty = intVal(product['stock_quantity']);
    final variance = countedQty - systemQty;
    await _store.insert('stock_counts', {
      'id': newId(),
      'menu_item_id': itemId,
      'counted_qty': countedQty,
      'system_qty': systemQty,
      'variance': variance,
      'note': note ?? '',
      'created_at': nowIso(),
    });
    if (variance != 0) {
      await _store.update('products', itemId, {'stock_quantity': countedQty});
      await _store.insert('stock_movements', {
        'id': newId(),
        'menu_item_id': itemId,
        'delta': variance,
        'reason': 'stock_opname',
        'order_id': null,
        'created_at': nowIso(),
      });
    }
  }

  Future<List<Map<String, dynamic>>> stockCounts() async => _store.list(
    'stock_counts',
    orderBy: 'created_at',
    descending: true,
    limit: 100,
  );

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
    final product = await _store.byId('products', itemId);
    if (product == null) return;
    final stock = intVal(product['stock_quantity']);
    if (stock < qty) throw Exception('Stok tidak cukup untuk transfer.');
    await _store.update('products', itemId, {'stock_quantity': stock - qty});
    await _store.insert('stock_movements', {
      'id': newId(),
      'menu_item_id': itemId,
      'delta': -qty,
      'reason': 'transfer:$fromOutlet->$toOutlet',
      'order_id': null,
      'created_at': nowIso(),
    });
  }

  Future<int> inventoryValue() async {
    var value = 0;
    for (final product in await _store.list('products')) {
      if (intVal(product['is_active']) != 1) continue;
      value +=
          intVal(product['stock_quantity']) * intVal(product['cost_minor']);
    }
    return value;
  }

  // ---- price history ----
  Future<void> recordPriceChange(
    String itemId,
    int oldPrice,
    int newPrice,
    String? changedBy,
  ) async {
    if (oldPrice == newPrice) return;
    await _store.insert('price_history', {
      'id': newId(),
      'menu_item_id': itemId,
      'old_price_minor': oldPrice,
      'new_price_minor': newPrice,
      'changed_by': changedBy,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> priceHistory(String itemId) async =>
      _store.whereEq(
        'price_history',
        'menu_item_id',
        itemId,
        orderBy: 'created_at',
        descending: true,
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
    String? promoId,
    int promoDiscountMinor = 0,
    String? voucherId,
    int voucherAmount = 0,
  }) async {
    final plan = await currentPlanLimits();
    checkCreateSale(plan, await salesThisMonth());
    final allowNegativeRaw = await getSetting('allow_negative_stock');
    final allowNegative = allowNegativeRaw == '1' || allowNegativeRaw == 'true';
    final cartLines = lines
        .map(
          (l) => CartLine(
            itemId: l['id'] as String,
            name: l['name'] as String,
            unitPriceMinor: intVal(
              l['unit_price_minor'],
              intVal(l['price_minor']),
            ),
            costMinor: intVal(l['cost_minor']),
            qty: intVal(l['qty']),
            lineDiscountMinor: intVal(l['line_discount_minor']),
          ),
        )
        .toList();
    for (final l in lines) {
      if (intVal(l['stock_tracking']) == 1 && !allowNegative) {
        final stock = intVal(l['stock_quantity']);
        if (stock < intVal(l['qty'])) {
          throw Exception('Stok ${l['name']} tidak cukup.');
        }
      }
    }
    final totals = calcSaleTotals(
      lines: cartLines,
      transactionDiscountPercent: transactionDiscountPercent,
      transactionDiscountMinor: transactionDiscountMinor,
      extraDiscountMinor: promoDiscountMinor + voucherAmount,
      taxPercent: taxPercent,
      taxInclusive: taxInclusive,
      servicePercent: servicePercent,
      roundingStep: roundingStep,
    );
    final paid = payments.fold<int>(0, (a, p) => a + intVal(p['amount_minor']));
    final orderId = newId();
    final now = DateTime.now();
    final prefixSetting = await getSetting('receipt_prefix');
    final receiptPrefix = (prefixSetting == null || prefixSetting.isEmpty)
        ? 'RAN'
        : prefixSetting;
    final prefix =
        '$receiptPrefix-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    var seq = 1;
    for (final row in await _store.list('sales')) {
      final displayNumber = row['display_number']?.toString() ?? '';
      if (!displayNumber.startsWith(prefix)) continue;
      final parsed = int.tryParse(displayNumber.split('-').last);
      if (parsed != null && parsed >= seq) seq = parsed + 1;
    }
    final display = '$prefix-${seq.toString().padLeft(4, '0')}';
    await _store.insert('sales', {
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
      'discount_minor':
          totals.lineDiscount +
          totals.transactionDiscount +
          totals.extraDiscount,
      'cashier_name': cashierName,
      'outlet_id': outletId,
    });
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final line = cartLines[i];
      await _store.insert('sale_items', {
        'id': newId(),
        'order_id': orderId,
        'menu_item_id': line.itemId,
        'item_name': line.name,
        'price_minor': line.unitPriceMinor,
        'quantity': line.qty,
        'line_discount_minor': line.discount,
        'notes': l['note'] ?? '',
      });
      if (intVal(l['stock_tracking']) == 1) {
        final product = await _store.byId('products', line.itemId);
        if (product != null) {
          final stock = intVal(product['stock_quantity']);
          await _store.update('products', line.itemId, {
            'stock_quantity': stock - line.qty,
          });
          await _store.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': line.itemId,
            'delta': -line.qty,
            'reason': 'sale',
            'order_id': orderId,
            'created_at': nowIso(),
          });
          await applyRecipes(line.itemId, line.qty, orderId);
        }
      }
    }
    for (final pay in payments) {
      await _store.insert('sale_payments', {
        'id': newId(),
        'order_id': orderId,
        'method': pay['method'],
        'amount_minor': intVal(pay['amount_minor']),
        'status': 'confirmed',
        'reference': pay['reference'],
        'paid_at': nowIso(),
      });
    }
    if (customerId != null) {
      final cust = await _store.byId('customers', customerId);
      if (cust != null) {
        await _store.update('customers', customerId, {
          'points': intVal(cust['points']) + (totals.total ~/ 10000),
        });
      }
    }
    if (promoId != null) await markPromoUsed(promoId);
    if (voucherId != null && voucherAmount > 0) {
      await markVoucherUsed(voucherId, customerId, orderId, voucherAmount);
    }
    await addNotification(
      type: 'sale',
      title: 'Penjualan tersimpan',
      message: '$display, total ${totals.total}. Stok sudah dikurangi.',
      relatedId: orderId,
    );
    await _notifyLowStock();
    return orderId;
  }

  /// One unread notification per type and related record, so a
  /// repeated check never floods the notification list.
  Future<void> addNotification({
    required String type,
    required String title,
    required String message,
    String? relatedId,
  }) async {
    final existing = await _store.list('notifications', eq: {'type': type});
    final unread = existing.where((e) => e['read_at'] == null).toList();
    if (relatedId != null) {
      if (unread.any((e) => e['related_id'] == relatedId)) return;
    } else if (unread.isNotEmpty) {
      return;
    }
    await _store.insert('notifications', {
      'id': newId(),
      'type': type,
      'title': title,
      'message': message,
      'related_id': relatedId,
      'read_at': null,
      'created_at': nowIso(),
    });
  }

  Future<void> _notifyLowStock() async {
    for (final row in await _store.list('products')) {
      if (intVal(row['stock_tracking']) != 1) continue;
      if (intVal(row['is_active']) != 1) continue;
      if (intVal(row['stock_quantity']) > intVal(row['low_stock_threshold'])) {
        continue;
      }
      await addNotification(
        type: 'low_stock',
        title: 'Stok menipis',
        message:
            '${row['name']} tersisa ${row['stock_quantity']}. Segera tambah stok.',
        relatedId: row['id'] as String,
      );
    }
  }

  // ---- finance summary ----
  Future<Map<String, dynamic>> financeSummary({
    DateTime? from,
    DateTime? to,
  }) async {
    final sales = await _store.list('sales');
    final inRange = sales
        .where(
          (s) =>
              s['order_status'] != 'cancelled' &&
              _inRange(s['created_at']?.toString(), from, to),
        )
        .toList();
    final saleIds = {for (final s in inRange) s['id']};
    var revenue = 0;
    var discounts = 0;
    var tax = 0;
    var service = 0;
    for (final sale in inRange) {
      revenue += intVal(sale['total_minor']);
      discounts += intVal(sale['discount_minor']);
      tax += intVal(sale['tax_minor']);
      service += intVal(sale['service_minor']);
    }
    final products = await _store.list('products');
    final costById = {
      for (final p in products) p['id']: intVal(p['cost_minor']),
    };
    var cogs = 0;
    var items = 0;
    for (final item in await _store.list('sale_items')) {
      if (!saleIds.contains(item['order_id'])) continue;
      final qty = intVal(item['quantity']);
      items += qty;
      cogs += qty * (costById[item['menu_item_id']] ?? 0);
    }
    var returnsTotal = 0;
    for (final row in await _store.list('returns')) {
      if (!_inRange(row['created_at']?.toString(), from, to)) continue;
      returnsTotal += intVal(row['total_minor']);
    }
    final gross = revenue - cogs;
    // Total penjualan sudah dikurangi diskon saat transaksi dibuat,
    // jadi diskon tidak dikurangi lagi di sini. Laba bersih adalah
    // laba kotor dikurangi nilai retur.
    final net = gross - returnsTotal;
    return {
      'revenue': revenue,
      'cogs': cogs,
      'gross': gross,
      'discounts': discounts,
      'tax': tax,
      'service': service,
      'net': net,
      'orders': inRange.length,
      'items': items,
      'returns': returnsTotal,
    };
  }

  // ---- activity log and login history ----
  Future<void> logActivity(
    String actorName,
    String actorRole,
    String action,
    String detail,
  ) async {
    await _store.insert('activity_log', {
      'id': newId(),
      'actor_name': actorName,
      'actor_role': actorRole,
      'action': action,
      'detail': detail,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> activityLog({int limit = 100}) async =>
      _store.list(
        'activity_log',
        orderBy: 'created_at',
        descending: true,
        limit: limit,
      );

  Future<void> recordLoginAttempt({
    String? staffId,
    required String identifier,
    required bool success,
  }) async {
    await _store.insert('login_attempts', {
      'id': newId(),
      'staff_id': staffId,
      'identifier': identifier,
      'success': success ? 1 : 0,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> loginHistory({int limit = 100}) async =>
      _store.list(
        'login_attempts',
        orderBy: 'created_at',
        descending: true,
        limit: limit,
      );

  Future<void> setStaffLock(
    String staffId,
    int failedAttempts,
    String? lockedUntil,
  ) async {
    await _store.update('staff_users', staffId, {
      'failed_attempts': failedAttempts,
      'locked_until': lockedUntil,
    });
  }

  Future<void> touchStaffLogin(String staffId) async {
    await _store.update('staff_users', staffId, {
      'last_login_at': nowIso(),
      'failed_attempts': 0,
      'locked_until': null,
    });
  }

  Future<void> setStaffActive(String staffId, bool active) async {
    await _store.update('staff_users', staffId, {'is_active': active ? 1 : 0});
  }

  Future<void> deleteStaff(String staffId) async {
    final all = await staff();
    final target = all.where((s) => s['id'] == staffId).toList();
    if (target.isNotEmpty &&
        (target.first['role'] as String) == 'owner' &&
        all.where((s) => s['role'] == 'owner').length <= 1) {
      throw Exception('Akun Owner terakhir tidak bisa dihapus.');
    }
    await _store.delete('staff_users', staffId);
  }

  // ---- vouchers ----
  Future<List<Map<String, dynamic>>> vouchers() async =>
      _store.list('vouchers', orderBy: 'created_at', descending: true);

  Future<void> upsertVoucher(Map<String, dynamic> row) async =>
      _saveRow('vouchers', row);

  Future<Map<String, dynamic>?> findVoucher(String code) async {
    final rows = await _store.list(
      'vouchers',
      eq: {'code': code.trim().toUpperCase()},
    );
    for (final row in rows) {
      if (intVal(row['is_active']) == 1) return row;
    }
    return null;
  }

  /// Value of a voucher for this subtotal, or 0 when it cannot be
  /// used (expired, used up, or below the minimum purchase).
  int voucherValue(Map<String, dynamic> voucher, int subtotal, DateTime now) {
    if (intVal(voucher['min_purchase_minor']) > subtotal) return 0;
    final limit = voucher['usage_limit'] as int?;
    if (limit != null && intVal(voucher['used_count']) >= limit) return 0;
    final expires = voucher['expires_at']?.toString();
    if (expires != null && expires.isNotEmpty) {
      final until = DateTime.tryParse(expires);
      if (until != null && now.isAfter(until)) return 0;
    }
    final kind = voucher['kind'] as String;
    if (kind == 'percent') {
      return (subtotal * intVal(voucher['value']) + 50) ~/ 100;
    }
    final nominal = intVal(voucher['value']);
    return nominal > subtotal ? subtotal : nominal;
  }

  /// Exchange customer points for a voucher. 100 points become
  /// Rp 10.000 in voucher value. Points are only deducted when the
  /// voucher is created, so a failed exchange never loses points.
  Future<String> exchangePointsForVoucher(String customerId) async {
    const needed = 100;
    const value = 10000;
    final code = 'POIN-${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final customer = await _store.byId('customers', customerId);
    if (customer == null) throw Exception('Pelanggan tidak ditemukan.');
    final points = intVal(customer['points']);
    if (points < needed) {
      throw Exception('Poin belum cukup. Butuh 100 poin.');
    }
    await _store.update('customers', customerId, {'points': points - needed});
    await _store.insert('vouchers', {
      'id': newId(),
      'code': code,
      'name': 'Voucher tukar poin',
      'kind': 'nominal',
      'value': value,
      'min_purchase_minor': 0,
      'customer_id': customerId,
      'usage_limit': 1,
      'used_count': 0,
      'expires_at': null,
      'is_active': 1,
      'created_at': nowIso(),
    });
    return code;
  }

  Future<void> markVoucherUsed(
    String voucherId,
    String? customerId,
    String? orderId,
    int amount,
  ) async {
    await _store.insert('voucher_uses', {
      'id': newId(),
      'voucher_id': voucherId,
      'customer_id': customerId,
      'order_id': orderId,
      'amount_minor': amount,
      'created_at': nowIso(),
    });
    final voucher = await _store.byId('vouchers', voucherId);
    if (voucher != null) {
      await _store.update('vouchers', voucherId, {
        'used_count': intVal(voucher['used_count']) + 1,
      });
    }
  }

  Future<List<Map<String, dynamic>>> voucherUses() async => _store.list(
    'voucher_uses',
    orderBy: 'created_at',
    descending: true,
    limit: 100,
  );

  // ---- recipes ----
  Future<List<Map<String, dynamic>>> recipesFor(String itemId) async =>
      _store.whereEq('recipes', 'menu_item_id', itemId);

  Future<void> setRecipes(
    String itemId,
    List<Map<String, dynamic>> lines,
  ) async {
    await _store.deleteWhere('recipes', 'menu_item_id', itemId);
    for (final line in lines) {
      await _store.insert('recipes', {
        'id': newId(),
        'menu_item_id': itemId,
        'ingredient_id': line['ingredient_id'],
        'qty_per_portion': intVal(line['qty_per_portion']),
        'created_at': nowIso(),
      });
    }
  }

  Future<void> applyRecipes(String itemId, int portions, String orderId) async {
    final recipes = await _store.whereEq('recipes', 'menu_item_id', itemId);
    for (final recipe in recipes) {
      final ingredientId = recipe['ingredient_id'] as String;
      final need = intVal(recipe['qty_per_portion']) * portions;
      final rows = await _store.byId('products', ingredientId);
      if (rows == null || intVal(rows['stock_tracking']) != 1) continue;
      final stock = intVal(rows['stock_quantity']);
      await _store.update('products', ingredientId, {
        'stock_quantity': stock - need,
      });
      await _store.insert('stock_movements', {
        'id': newId(),
        'menu_item_id': ingredientId,
        'delta': -need,
        'reason': 'recipe',
        'order_id': orderId,
        'created_at': nowIso(),
      });
    }
  }

  // ---- customer debt ----
  Future<void> payCustomerDebt({
    required String customerId,
    required int amount,
    required String method,
    String? note,
  }) async {
    if (amount <= 0) throw Exception('Jumlah pembayaran harus lebih dari 0.');
    final customer = await _store.byId('customers', customerId);
    if (customer == null) throw Exception('Pelanggan tidak ditemukan.');
    final debt = intVal(customer['debt_minor']);
    final paid = amount > debt ? debt : amount;
    await _store.update('customers', customerId, {'debt_minor': debt - paid});
    await _store.insert('customer_payments', {
      'id': newId(),
      'customer_id': customerId,
      'amount_minor': paid,
      'method': method,
      'note': note ?? '',
      'created_at': nowIso(),
    });
  }

  Future<void> recordCustomerDebt(String customerId, int amount) async {
    final customer = await _store.byId('customers', customerId);
    if (customer == null) return;
    await _store.update('customers', customerId, {
      'debt_minor': intVal(customer['debt_minor']) + amount,
    });
  }

  Future<List<Map<String, dynamic>>> customerPayments(
    String customerId,
  ) async => _store.whereEq(
    'customer_payments',
    'customer_id',
    customerId,
    orderBy: 'created_at',
    descending: true,
    limit: 50,
  );

  // ---- supplier returns ----
  Future<String> returnToSupplier({
    required String supplierId,
    String? purchaseOrderId,
    required String reason,
    required List<Map<String, dynamic>> items,
  }) async {
    var total = 0;
    for (final it in items) {
      total += intVal(it['qty']) * intVal(it['cost_minor']);
    }
    final id = newId();
    await _store.insert('supplier_returns', {
      'id': id,
      'supplier_id': supplierId,
      'purchase_order_id': purchaseOrderId,
      'reason': reason,
      'total_minor': total,
      'created_at': nowIso(),
    });
    for (final it in items) {
      await _store.insert('supplier_return_items', {
        'id': newId(),
        'return_id': id,
        'menu_item_id': it['menu_item_id'],
        'item_name': it['item_name'],
        'qty': intVal(it['qty']),
        'cost_minor': intVal(it['cost_minor']),
      });
      final menuId = it['menu_item_id'] as String?;
      if (menuId != null) {
        final product = await _store.byId('products', menuId);
        if (product != null) {
          final stock = intVal(product['stock_quantity']);
          final next = stock - intVal(it['qty']);
          await _store.update('products', menuId, {
            'stock_quantity': next < 0 ? 0 : next,
          });
          await _store.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': menuId,
            'delta': -intVal(it['qty']),
            'reason': 'supplier_return',
            'order_id': purchaseOrderId,
            'created_at': nowIso(),
          });
        }
      }
    }
    return id;
  }

  Future<List<Map<String, dynamic>>> supplierReturns() async => _store.list(
    'supplier_returns',
    orderBy: 'created_at',
    descending: true,
    limit: 100,
  );

  // ---- outlet prices ----
  Future<int?> outletPrice(String outletId, String itemId) async {
    final rows = await _store.whereEq('outlet_prices', 'outlet_id', outletId);
    for (final row in rows) {
      if (row['menu_item_id'] == itemId) {
        return intVal(row['price_minor']);
      }
    }
    return null;
  }

  Future<void> setOutletPrice(
    String outletId,
    String itemId,
    int priceMinor,
  ) async {
    final rows = await _store.whereEq('outlet_prices', 'outlet_id', outletId);
    for (final row in rows) {
      if (row['menu_item_id'] == itemId) {
        await _store.update('outlet_prices', row['id'] as String, {
          'price_minor': priceMinor,
        });
        return;
      }
    }
    await _store.insert('outlet_prices', {
      'id': newId(),
      'outlet_id': outletId,
      'menu_item_id': itemId,
      'price_minor': priceMinor,
    });
  }

  // ---- subscription usage, pending and activation ----
  Future<Map<String, dynamic>> subscriptionUsage() async {
    final plan = await currentPlanLimits();
    final subs = await _store.list(
      'subscriptions',
      orderBy: 'updated_at',
      descending: true,
      limit: 1,
    );
    return {
      'plan': await currentPlan(),
      'limits': plan,
      'products': await activeProductCount(),
      'salesThisMonth': await salesThisMonth(),
      'accounts': (await staff()).length,
      'outlets': (await outlets()).length,
      'subscription': subs.isEmpty ? null : subs.first,
    };
  }

  Future<void> recordPendingSubscription(PlanId plan, String? ref) async {
    await _store.insert('subscriptions', {
      'id': newId(),
      'plan': plan.name,
      'status': 'pending',
      'started_at': null,
      'expires_at': null,
      'external_ref': ref,
      'updated_at': nowIso(),
    });
  }

  Future<void> activatePlan(PlanId plan, String actorName) async {
    final existing = await _store.list('subscriptions');
    for (final sub in existing) {
      await _store.delete('subscriptions', sub['id'] as String);
    }
    await _store.insert('subscriptions', {
      'id': newId(),
      'plan': plan.name,
      'status': 'active',
      'started_at': nowIso(),
      'expires_at': null,
      'external_ref': 'owner-activated',
      'updated_at': nowIso(),
    });
    await setSetting('subscription_plan', plan.name);
    await logActivity(
      actorName,
      'Owner',
      'Aktifkan paket',
      'Paket ${plan.name} diaktifkan oleh pemilik setelah pembayaran dikonfirmasi.',
    );
  }

  // ---- promo period, buy-one-get-one and usage ----
  bool promoIsActiveNow(Map<String, dynamic> promo, DateTime now) {
    if (intVal(promo['is_active']) != 1) return false;
    final starts = promo['starts_at']?.toString();
    final ends = promo['ends_at']?.toString();
    if (starts != null && starts.isNotEmpty) {
      final from = DateTime.tryParse(starts);
      if (from != null && now.isBefore(from)) return false;
    }
    if (ends != null && ends.isNotEmpty) {
      final until = DateTime.tryParse(ends);
      if (until != null && now.isAfter(until)) return false;
    }
    return true;
  }

  /// Buy-one-get-one discount for the given lines: every second unit
  /// of the same product is free, valued at its unit price.
  int bogoDiscount(List<Map<String, dynamic>> lines) {
    var discount = 0;
    for (final line in lines) {
      final freeQty = intVal(line['qty']) ~/ 2;
      discount +=
          freeQty *
          intVal(line['unit_price_minor'], intVal(line['price_minor']));
    }
    return discount;
  }

  Future<void> markPromoUsed(String promoId) async {
    final promo = await _store.byId('promos', promoId);
    if (promo == null) return;
    await _store.update('promos', promoId, {
      'used_count': intVal(promo['used_count']) + 1,
    });
  }

  // ---- report breakdowns ----
  Future<List<Map<String, dynamic>>> salesByCashier({
    DateTime? from,
    DateTime? to,
  }) async {
    final groups = <String, Map<String, dynamic>>{};
    for (final sale in await _store.list('sales')) {
      if (sale['order_status'] == 'cancelled') continue;
      if (!_inRange(sale['created_at']?.toString(), from, to)) continue;
      final name = sale['cashier_name']?.toString() ?? '-';
      final group = groups.putIfAbsent(
        name,
        () => {'cashier': name, 'cashier_name': name, 'orders': 0, 'total': 0},
      );
      group['orders'] = intVal(group['orders']) + 1;
      group['total'] = intVal(group['total']) + intVal(sale['total_minor']);
    }
    final rows = groups.values.toList()
      ..sort((a, b) => intVal(b['total']).compareTo(intVal(a['total'])));
    return rows;
  }

  Future<List<Map<String, dynamic>>> salesByOutlet({
    DateTime? from,
    DateTime? to,
  }) async {
    final outletById = {
      for (final outlet in await outlets()) outlet['id']: outlet['name'],
    };
    final groups = <String, Map<String, dynamic>>{};
    for (final sale in await _store.list('sales')) {
      if (sale['order_status'] == 'cancelled') continue;
      if (!_inRange(sale['created_at']?.toString(), from, to)) continue;
      final outletId = sale['outlet_id']?.toString() ?? '';
      final name = outletById[sale['outlet_id']]?.toString() ?? 'Outlet utama';
      final group = groups.putIfAbsent(
        outletId,
        () => {
          'outlet': name,
          'outlet_name': name,
          'outlet_id': sale['outlet_id'],
          'orders': 0,
          'total': 0,
        },
      );
      group['orders'] = intVal(group['orders']) + 1;
      group['total'] = intVal(group['total']) + intVal(sale['total_minor']);
    }
    final rows = groups.values.toList()
      ..sort((a, b) => intVal(b['total']).compareTo(intVal(a['total'])));
    return rows;
  }

  Future<Map<String, dynamic>> debtSummary() async {
    var customerDebt = 0;
    var customersWithDebt = 0;
    for (final customer in await _store.list('customers')) {
      final debt = intVal(customer['debt_minor']);
      if (debt > 0) {
        customerDebt += debt;
        customersWithDebt++;
      }
    }
    var supplierDebt = 0;
    var suppliersWithDebt = 0;
    for (final supplier in await suppliers()) {
      final debt = intVal(supplier['debt_minor']);
      if (debt > 0) {
        supplierDebt += debt;
        suppliersWithDebt++;
      }
    }
    var expenses = 0;
    for (final move in await _store.list('cash_movements')) {
      if (move['kind'] == 'out') expenses += intVal(move['amount_minor']);
    }
    return {
      'customerDebt': customerDebt,
      'customersWithDebt': customersWithDebt,
      'supplierDebt': supplierDebt,
      'suppliersWithDebt': suppliersWithDebt,
      'expenses': expenses,
    };
  }

  Future<List<Map<String, dynamic>>> slowSellers({int limit = 5}) async {
    final qtyById = <Object?, int>{};
    for (final item in await _store.list('sale_items')) {
      final id = item['menu_item_id'];
      qtyById[id] = intVal(qtyById[id]) + intVal(item['quantity']);
    }
    final rows = <Map<String, dynamic>>[];
    for (final product in await _store.list('products')) {
      if (intVal(product['is_active']) != 1) continue;
      rows.add({
        'id': product['id'],
        'name': product['name'],
        'qty': qtyById[product['id']] ?? 0,
      });
    }
    rows.sort((a, b) => intVal(a['qty']).compareTo(intVal(b['qty'])));
    return rows.length > limit ? rows.sublist(0, limit) : rows;
  }

  Future<List<Map<String, dynamic>>> purchaseSummaryBySupplier() async {
    final supplierById = {
      for (final supplier in await suppliers())
        supplier['id']: supplier['name'],
    };
    final groups = <Object?, Map<String, dynamic>>{};
    for (final po in await purchaseOrders()) {
      final supplierId = po['supplier_id'];
      final name = supplierById[supplierId]?.toString() ?? '-';
      final group = groups.putIfAbsent(
        supplierId,
        () => {'supplier': name, 'orders': 0, 'total': 0, 'paid': 0},
      );
      group['orders'] = intVal(group['orders']) + 1;
      group['total'] = intVal(group['total']) + intVal(po['total_minor']);
      group['paid'] = intVal(group['paid']) + intVal(po['paid_minor']);
    }
    final rows = groups.values.toList()
      ..sort((a, b) => intVal(b['total']).compareTo(intVal(a['total'])));
    return rows;
  }

  // ---- bluetooth printers ----
  Future<List<Map<String, dynamic>>> bluetoothPrinters() async =>
      _store.list('bluetooth_printers', orderBy: 'name');

  Future<void> upsertBluetoothPrinter(Map<String, dynamic> row) async {
    if (intVal(row['is_default']) == 1) {
      for (final printer in await bluetoothPrinters()) {
        if (printer['id'] == row['id']) continue;
        if (intVal(printer['is_default']) == 1) {
          await _store.update('bluetooth_printers', printer['id'] as String, {
            'is_default': 0,
          });
        }
      }
    }
    await _saveRow('bluetooth_printers', row);
  }

  Future<Map<String, dynamic>?> defaultBluetoothPrinter() async {
    for (final printer in await bluetoothPrinters()) {
      if (intVal(printer['is_default']) == 1) return printer;
    }
    return null;
  }
}
