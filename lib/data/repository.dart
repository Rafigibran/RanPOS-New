import '../core/money.dart';
import '../core/plain_text.dart';
import 'store.dart';

/// Repository over the local database only. UI never touches the
/// store directly. There is no server and no multi table
/// transaction: writes are sequential, stock is validated before anything
/// is written, and a failure part way through leaves the rows already
/// written in place. Callers report the failure instead of pretending
/// the whole operation succeeded. Money is always an integer in the
/// Money is always an integer in the
/// smallest unit.

/// Money still owed on a debt row: total minus installments.
/// Never negative.
int debtRemaining(Map<String, dynamic> debt) {
  final remaining = intVal(debt['total_minor']) - intVal(debt['paid_minor']);
  return remaining < 0 ? 0 : remaining;
}

/// A debt is overdue when it is still open and its due date
/// (a calendar date) is before today. Overdue is always
/// computed, never stored as a separate status.
bool isDebtOverdue(Map<String, dynamic> debt, DateTime now) {
  if (debt['status'] != 'open') return false;
  final due = DateTime.tryParse(debt['due_date'] as String? ?? '');
  if (due == null) return false;
  final local = due.toLocal();
  final dueDay = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  return dueDay.isBefore(today);
}

/// True when two reservations overlap in time. Touching
/// end to start (one ends exactly when the other begins)
/// is not an overlap.
bool reservationsOverlap(
  DateTime aStart,
  int aMinutes,
  DateTime bStart,
  int bMinutes,
) {
  final aEnd = aStart.add(Duration(minutes: aMinutes));
  final bEnd = bStart.add(Duration(minutes: bMinutes));
  return aStart.isBefore(bEnd) && bStart.isBefore(aEnd);
}

class Repository {
  final DataStore _store;

  Repository({DataStore? store}) : _store = store ?? createStore();

  Future<Map<String, dynamic>?> business() async {
    final byId = await _store.byId('business_profile', 'main');
    if (byId != null) return byId;
    final rows = await _store.list('business_profile', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveBusiness(Map<String, dynamic> b) async {
    final existing = await business();
    final row = {
      'id': 'main',
      'name': b['name'] ?? existing?['name'] ?? '',
      'currency_code': b['currency_code'] ?? existing?['currency_code'] ?? '',
      'currency_symbol':
          b['currency_symbol'] ?? existing?['currency_symbol'] ?? '',
      'tax_percent': intVal(b['tax_percent'], intVal(existing?['tax_percent'])),
      'tax_inclusive': boolVal(b['tax_inclusive']) ? 1 : 0,
      'address': b['address'] ?? existing?['address'] ?? '',
      'phone': b['phone'] ?? existing?['phone'] ?? '',
      'service_percent': intVal(
        b['service_percent'],
        intVal(existing?['service_percent']),
      ),
      'email': b['email'] ?? existing?['email'],
      'receipt_footer': b['receipt_footer'] ?? existing?['receipt_footer'],
      'logo_path': b['logo_path'] ?? existing?['logo_path'],
      'updated_at': nowIso(),
    };
    await _store.upsert('business_profile', row);
  }

  /// Simple key/value app settings (date format, auto lock,
  /// negative stock, rounding, receipt prefix, payment methods).
  Future<String?> getSetting(String key) async {
    final rows = await _store.whereEq('app_settings', 'key', key, limit: 1);
    if (rows.isEmpty) return null;
    final value = rows.first['value'];
    return value?.toString();
  }

  Future<void> setSetting(String key, String value) async {
    await _store.upsert('app_settings', {
      'key': key,
      'value': value,
    }, onConflict: 'key');
  }

  Future<Map<String, String>> allSettings() async {
    final rows = await _store.list('app_settings');
    return {
      for (final r in rows) r['key'] as String: r['value']?.toString() ?? '',
    };
  }

  /// First-run setup. The app starts truly empty: no demo menu, no demo
  /// floors, no demo orders. The user adds everything themselves.
  Future<void> ensureSeeded() async {
    // Intentionally a no-op: no sample data is ever created.
  }

  Future<void> clearAllData() async {
    const tables = [
      'sale_payments',
      'sale_items',
      'return_items',
      'purchase_items',
      'supplier_return_items',
      'voucher_uses',
      'stock_movements',
      'recipes',
      'sales',
      'returns',
      'purchase_orders',
      'supplier_returns',
      'vouchers',
      'notifications',
      'products',
      'categories',
      'customers',
      'tables',
      'floors',
      'outlets',
      'staff_users',
      'suppliers',
      'shifts',
      'cash_movements',
      'promos',
      'held_sales',
      'price_history',
      'stock_counts',
      'activity_log',
      'customer_payments',
      'outlet_prices',
      'bluetooth_printers',
    ];
    for (final table in tables) {
      final rows = await _store.list(table);
      for (final row in rows) {
        final id = row['id'];
        if (id is String) {
          await _store.delete(table, id);
        }
      }
    }
  }

  // ---- reads ----
  Future<List<Map<String, dynamic>>> categories() async =>
      _store.list('categories', orderBy: 'sort_order');
  Future<List<Map<String, dynamic>>> menuItems() async =>
      _store.list('products', orderBy: 'name');
  Future<List<Map<String, dynamic>>> customers() async =>
      _store.list('customers', orderBy: 'name');
  Future<List<Map<String, dynamic>>> floors() async =>
      _store.list('floors', orderBy: 'sort_order');
  Future<List<Map<String, dynamic>>> tables() async =>
      _store.list('tables', orderBy: 'label');
  Future<List<Map<String, dynamic>>> orders() async =>
      _store.list('sales', orderBy: 'created_at', descending: true);

  Future<List<Map<String, dynamic>>> ordersForCustomer(
    String customerId,
  ) async => _store.whereEq(
    'sales',
    'customer_id',
    customerId,
    orderBy: 'created_at',
    descending: true,
    limit: 50,
  );

  Future<Map<String, dynamic>?> openOrderForTable(String tableId) async {
    final rows = await _store.whereEq(
      'sales',
      'table_id',
      tableId,
      orderBy: 'created_at',
      descending: true,
    );
    for (final row in rows) {
      final status = row['order_status'] as String?;
      if (status != 'completed' && status != 'cancelled') return row;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> orderItems(String orderId) async =>
      _store.whereEq('sale_items', 'order_id', orderId);
  Future<List<Map<String, dynamic>>> paymentsFor(String orderId) async =>
      _store.whereEq('sale_payments', 'order_id', orderId);
  Future<List<Map<String, dynamic>>> notifications() async =>
      _store.list('notifications', orderBy: 'created_at', descending: true);
  Future<List<Map<String, dynamic>>> stockMovements() async => _store.list(
    'stock_movements',
    orderBy: 'created_at',
    descending: true,
    limit: 100,
  );
  Future<Map<String, dynamic>?> orderById(String id) async =>
      _store.byId('sales', id);

  Future<Set<String>> occupiedTableIds() async {
    final rows = await _store.list('sales');
    final ids = <String>{};
    for (final row in rows) {
      final status = row['order_status'] as String?;
      if (status != 'in_progress' && status != 'ready') continue;
      final tableId = row['table_id'];
      if (tableId is String) ids.add(tableId);
    }
    return ids;
  }

  Future<void> markNotificationsRead() async {
    final rows = await _store.list('notifications', eq: {'read_at': null});
    for (final row in rows) {
      final id = row['id'];
      if (id is String) {
        await _store.update('notifications', id, {'read_at': nowIso()});
      }
    }
  }

  Future<void> notify(
    String type,
    String title,
    String message, [
    String? relatedId,
  ]) async {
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

  // ---- menu / customers / tables CRUD ----
  Future<void> upsertMenuItem(Map<String, dynamic> item) async {
    await _store.upsert('products', Map<String, dynamic>.from(item));
  }

  Future<void> archiveMenuItem(String id) async {
    await _store.update('products', id, {'is_active': 0});
  }

  Future<void> upsertCategory(Map<String, dynamic> c) async {
    await _store.upsert('categories', Map<String, dynamic>.from(c));
  }

  Future<void> deleteCategory(String id) async {
    final count = await _store.count('products', eq: {'category_id': id});
    if (count > 0) throw Exception('Kategori masih dipakai produk.');
    await _store.delete('categories', id);
  }

  Future<void> upsertCustomer(Map<String, dynamic> c) async {
    await _store.upsert('customers', Map<String, dynamic>.from(c));
  }

  Future<void> upsertTable(Map<String, dynamic> t) async {
    await _store.upsert('tables', Map<String, dynamic>.from(t));
  }

  Future<void> deleteTable(String id) async {
    final occupied = await occupiedTableIds();
    if (occupied.contains(id)) {
      throw Exception('Meja sedang dipakai pesanan aktif.');
    }
    await _store.delete('tables', id);
  }

  Future<void> upsertFloor(Map<String, dynamic> f) async {
    await _store.upsert('floors', Map<String, dynamic>.from(f));
  }

  Future<void> deleteFloor(String id) async {
    final count = await _store.count('tables', eq: {'floor_id': id});
    if (count > 0) throw Exception('Lantai masih punya meja.');
    await _store.delete('floors', id);
  }

  Future<void> adjustStock(
    String itemId,
    int delta,
    String reason,
    String? orderId,
  ) async {
    final row = await _store.byId('products', itemId);
    if (row == null) return;
    final next = intVal(row['stock_quantity']) + delta;
    if (next < 0) throw Exception('Stok tidak boleh kurang dari nol.');
    await _store.update('products', itemId, {'stock_quantity': next});
    await _insertStockMovement(itemId, delta, reason, orderId);
  }

  Future<void> _insertStockMovement(
    String itemId,
    int delta,
    String reason,
    String? orderId,
  ) async {
    await _store.insert('stock_movements', {
      'id': newId(),
      'menu_item_id': itemId,
      'delta': delta,
      'reason': reason,
      'order_id': orderId,
      'created_at': nowIso(),
    });
  }

  Future<String> _nextDisplayNumber() async {
    final now = DateTime.now();
    final prefixSetting = await getSetting('receipt_prefix');
    final receiptPrefix = (prefixSetting == null || prefixSetting.isEmpty)
        ? 'RAN'
        : prefixSetting;
    final prefix =
        '$receiptPrefix-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-';
    final rows = await _store.list('sales', orderBy: 'display_number');
    var seq = 0;
    for (final row in rows) {
      final display = row['display_number'] as String?;
      if (display == null || !display.startsWith(prefix)) continue;
      final parsed = int.tryParse(display.split('-').last) ?? 0;
      if (parsed > seq) seq = parsed;
    }
    return orderDisplayNumber(now, seq + 1, receiptPrefix);
  }

  // ---- orders ----
  Future<String> createOrder({
    required String type,
    String? customerId,
    String? tableId,
    required int guests,
    required List<Map<String, dynamic>> cart, // menu item maps + qty
    required int taxPercent,
    required bool taxInclusive,
  }) async {
    if (cart.isEmpty) throw Exception('Pesanan butuh minimal satu item.');
    if (type == 'dine_in' && tableId != null) {
      final occupied = await occupiedTableIds();
      if (occupied.contains(tableId)) {
        throw Exception('Meja sudah dipakai pesanan lain yang masih aktif.');
      }
    }
    // Validate stock before writing anything.
    for (final line in cart) {
      final tracking = intVal(line['stock_tracking']) == 1;
      if (tracking) {
        final qty = intVal(line['qty']);
        final stock = intVal(line['stock_quantity']);
        final active = intVal(line['is_active']) == 1;
        if (!active) throw Exception('Ada produk nonaktif di keranjang.');
        if (stock < qty) {
          throw Exception('Stok tidak cukup untuk salah satu item.');
        }
      }
    }
    final lines = cart
        .map(
          (l) => (
            price: intVal(l['price_minor']),
            qty: intVal(l['qty']),
            discount: 0,
          ),
        )
        .toList();
    final totals = calcTotals(
      lines: lines,
      taxPercent: taxPercent,
      taxInclusive: taxInclusive,
    );
    final orderId = newId();
    final display = await _nextDisplayNumber();
    // Sequential writes: sale, items, stock, recipe stock, notification.
    // A failure part way through leaves earlier rows in place and is
    // reported by the thrown error, never reported as a full success.
    await _store.insert('sales', {
      'id': orderId,
      'display_number': display,
      'order_type': type,
      'customer_id': customerId,
      'table_id': tableId,
      'guest_count': guests,
      'order_status': 'in_progress',
      'payment_status': 'unpaid',
      'notes': null,
      'subtotal_minor': totals.subtotal,
      'tax_minor': totals.tax,
      'total_minor': totals.total,
      'created_at': nowIso(),
      'updated_at': nowIso(),
      'cancel_reason': null,
      'service_minor': 0,
      'discount_minor': 0,
      'cashier_name': null,
      'outlet_id': null,
      'kitchen_status': 'new',
      'split_group': null,
    });
    for (final line in cart) {
      final productId = line['id'] as String;
      final qty = intVal(line['qty']);
      await _store.insert('sale_items', {
        'id': newId(),
        'order_id': orderId,
        'menu_item_id': productId,
        'item_name': line['name'],
        'price_minor': intVal(line['price_minor']),
        'quantity': qty,
        'line_discount_minor': 0,
        'notes': line['note'] ?? '',
      });
      if (intVal(line['stock_tracking']) == 1) {
        await _store.update('products', productId, {
          'stock_quantity': intVal(line['stock_quantity']) - qty,
        });
        await _insertStockMovement(productId, -qty, 'order_confirmed', orderId);
        // Recipe ingredients are consumed per portion.
        final recipes = await _store.whereEq(
          'recipes',
          'menu_item_id',
          productId,
        );
        for (final recipe in recipes) {
          final ingredientId = recipe['ingredient_id'] as String;
          final need = intVal(recipe['qty_per_portion']) * qty;
          final ingredient = await _store.byId('products', ingredientId);
          if (ingredient == null) continue;
          if (intVal(ingredient['stock_tracking']) != 1) continue;
          await _store.update('products', ingredientId, {
            'stock_quantity': intVal(ingredient['stock_quantity']) - need,
          });
          await _insertStockMovement(ingredientId, -need, 'recipe', orderId);
        }
      }
    }
    await notify(
      'order_created',
      'Pesanan baru $display',
      'Pesanan dibuat dan dikirim ke dapur.',
      orderId,
    );
    return orderId;
  }

  Future<void> addItemToOrder(
    String orderId,
    Map<String, dynamic> item,
    int qty,
  ) async {
    final order = await orderById(orderId);
    if (order == null) return;
    if (order['order_status'] == 'completed' ||
        order['order_status'] == 'cancelled') {
      throw Exception('Pesanan sudah selesai dan tidak bisa diubah.');
    }
    final payStatus = order['payment_status'] as String?;
    if (payStatus == 'paid' || payStatus == 'refunded') {
      throw Exception('Pesanan sudah lunas dan tidak bisa diubah.');
    }
    final itemId = item['id'] as String;
    final tracking = intVal(item['stock_tracking']) == 1;
    if (tracking && intVal(item['stock_quantity']) < qty) {
      throw Exception('Stok tidak cukup untuk salah satu item.');
    }
    await _store.insert('sale_items', {
      'id': newId(),
      'order_id': orderId,
      'menu_item_id': itemId,
      'item_name': item['name'],
      'price_minor': intVal(item['price_minor']),
      'quantity': qty,
      'line_discount_minor': 0,
      'notes': '',
    });
    if (tracking) {
      await _store.update('products', itemId, {
        'stock_quantity': intVal(item['stock_quantity']) - qty,
      });
      await _insertStockMovement(itemId, -qty, 'order_item_added', orderId);
    }
    await _recalcTotals(orderId);
  }

  Future<int> _confirmedPaidTotal(String orderId) async {
    final payments = await paymentsFor(orderId);
    var paid = 0;
    for (final payment in payments) {
      if (payment['status'] == 'confirmed') {
        paid += intVal(payment['amount_minor']);
      }
    }
    return paid;
  }

  Future<void> _recalcTotals(String orderId) async {
    final order = await orderById(orderId);
    if (order == null) return;
    final biz = await business();
    final taxPercent = biz == null ? 5 : intVal(biz['tax_percent'], 5);
    final taxInclusive = biz != null && boolVal(biz['tax_inclusive']);
    final items = await orderItems(orderId);
    final lines = items
        .map(
          (i) => (
            price: intVal(i['price_minor']),
            qty: intVal(i['quantity']),
            discount: intVal(i['line_discount_minor']),
          ),
        )
        .toList();
    final t = calcTotals(
      lines: lines,
      taxPercent: taxPercent,
      taxInclusive: taxInclusive,
    );
    // Recompute the payment status from confirmed payments only, so adding
    // an item to a partially-paid order keeps the status truthful.
    final paid = await _confirmedPaidTotal(orderId);
    final payStatus = paid >= t.total
        ? 'paid'
        : (paid > 0 ? 'partially_paid' : 'unpaid');
    await _store.update('sales', orderId, {
      'subtotal_minor': t.subtotal,
      'tax_minor': t.tax,
      'total_minor': t.total,
      'payment_status': payStatus,
      'updated_at': nowIso(),
    });
  }

  /// Allowed order-status transitions. Terminal states (completed,
  /// cancelled) can never change again, which also prevents double
  /// stock returns and double refunds.
  static const Map<String, List<String>> _allowedTransitions = {
    'in_progress': ['ready', 'cancelled'],
    'ready': ['completed', 'cancelled'],
  };

  Future<void> updateOrderStatus(
    String orderId,
    String status, {
    String? reason,
  }) async {
    final order = await orderById(orderId);
    if (order == null) return;
    final current = order['order_status'] as String;
    if (current == status) return;
    final allowed = _allowedTransitions[current] ?? const [];
    if (!allowed.contains(status)) {
      throw Exception(
        'Status pesanan tidak bisa diubah dari $current ke $status.',
      );
    }
    var paymentStatus = order['payment_status'] as String;
    if (status == 'cancelled') {
      // Mark confirmed payments as refunded so revenue reports stay
      // correct and the cancelled order can never be paid again.
      final payments = await paymentsFor(orderId);
      var hasConfirmed = false;
      for (final payment in payments) {
        if (payment['status'] != 'confirmed') continue;
        hasConfirmed = true;
        final paymentId = payment['id'];
        if (paymentId is String) {
          await _store.update('sale_payments', paymentId, {
            'status': 'refunded',
          });
        }
      }
      if (hasConfirmed) paymentStatus = 'refunded';
      // Return stock for this order (runs exactly once: a cancelled
      // order can never be cancelled again).
      final items = await orderItems(orderId);
      for (final item in items) {
        final menuId = item['menu_item_id'] as String?;
        if (menuId == null) continue;
        final menu = await _store.byId('products', menuId);
        if (menu == null) continue;
        if (intVal(menu['stock_tracking']) != 1) continue;
        final qty = intVal(item['quantity']);
        await _store.update('products', menuId, {
          'stock_quantity': intVal(menu['stock_quantity']) + qty,
        });
        await _insertStockMovement(menuId, qty, 'order_cancelled', orderId);
      }
      await notify(
        'order_cancelled',
        'Pesanan dibatalkan',
        '${order['display_number']} dibatalkan.',
        orderId,
      );
    }
    await _store.update('sales', orderId, {
      'order_status': status,
      'payment_status': paymentStatus,
      'updated_at': nowIso(),
      if (reason != null) 'cancel_reason': reason,
    });
    if (status == 'ready') {
      await notify(
        'order_ready',
        'Pesanan siap',
        '${order['display_number']} siap disajikan.',
        orderId,
      );
    }
  }

  Future<void> recordPayment(
    String orderId,
    String method,
    int amountMinor, {
    String? debtNote,
  }) async {
    final order = await orderById(orderId);
    if (order == null) throw Exception('Pesanan tidak ditemukan.');
    if (order['order_status'] == 'cancelled') {
      throw Exception('Pesanan yang dibatalkan tidak bisa dibayar.');
    }
    if (order['payment_status'] == 'refunded') {
      throw Exception('Pembayaran pesanan ini sudah dikembalikan.');
    }
    await _store.insert('sale_payments', {
      'id': newId(),
      'order_id': orderId,
      'method': method,
      'amount_minor': amountMinor,
      'status': 'confirmed',
      'reference': null,
      'paid_at': nowIso(),
    });
    final paid = await _confirmedPaidTotal(orderId);
    final total = intVal(order['total_minor']);
    await _store.update('sales', orderId, {
      'payment_status': paid >= total ? 'paid' : 'partially_paid',
      'updated_at': nowIso(),
    });
    await _applyPaymentToOpenDebt(orderId, method, amountMinor, note: debtNote);
    await notify(
      'payment_completed',
      'Pembayaran tercatat',
      'Pembayaran tercatat untuk ${order['display_number']}.',
      orderId,
    );
  }

  /// Advances the oldest open debt of an order by a payment just
  /// recorded for that order, and writes the matching installment
  /// row. The applied amount is capped at the remaining debt, so
  /// a payment larger than the remainder (for example when items
  /// were added after the debt was created) never overpays the
  /// debt. When no open debt exists this does nothing, so paying
  /// a plain order through this path stays unchanged.
  Future<void> _applyPaymentToOpenDebt(
    String orderId,
    String method,
    int amountMinor, {
    String? note,
  }) async {
    final debts = await _store.whereEq(
      'debts',
      'order_id',
      orderId,
      orderBy: 'created_at',
    );
    final open = debts.where((d) => d['status'] == 'open').toList();
    if (open.isEmpty) return;
    final debt = open.first;
    final debtId = debt['id'] as String;
    final total = intVal(debt['total_minor']);
    final paid = intVal(debt['paid_minor']);
    final applied = (paid + amountMinor).clamp(0, total) - paid;
    if (applied <= 0) return;
    await _store.insert('debt_payments', {
      'id': newId(),
      'debt_id': debtId,
      'amount_minor': applied,
      'method': method,
      'note': note,
      'paid_at': nowIso(),
      'created_at': nowIso(),
    });
    final newPaid = paid + applied;
    await _store.update('debts', debtId, {
      'paid_minor': newPaid,
      'status': newPaid >= total ? 'paid' : 'open',
    });
  }

  // ---- debts ----
  Future<List<Map<String, dynamic>>> debts() async =>
      _store.list('debts', orderBy: 'created_at', descending: true);

  Future<Map<String, dynamic>?> debtForOrder(String orderId) async {
    final rows = await _store.whereEq('debts', 'order_id', orderId, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Debts with the customer name and order number attached,
  /// newest first.
  Future<List<Map<String, dynamic>>> debtsWithCustomers() async {
    final rows = await debts();
    final customers = await _store.list('customers');
    final byCustomerId = {for (final c in customers) c['id'] as String: c};
    final sales = await _store.list('sales');
    final bySaleId = {for (final s in sales) s['id'] as String: s};
    return [
      for (final d in rows)
        {
          ...d,
          'customer_name':
              byCustomerId[d['customer_id']]?['name'] ?? 'Pelanggan',
          'display_number': bySaleId[d['order_id']]?['display_number'],
        },
    ];
  }

  Future<List<Map<String, dynamic>>> debtPayments(String debtId) async =>
      _store.whereEq(
        'debt_payments',
        'debt_id',
        debtId,
        orderBy: 'paid_at',
        descending: true,
      );

  /// Creates the debt left by a credit sale: the part of the
  /// order total that was not paid at checkout. One open debt
  /// per order at most.
  Future<String> createDebt({
    required String customerId,
    required String orderId,
    required int totalMinor,
    required DateTime dueDate,
  }) async {
    if (totalMinor <= 0) {
      throw Exception('Sisa hutang harus lebih dari nol.');
    }
    final customer = await _store.byId('customers', customerId);
    if (customer == null) throw Exception('Pelanggan tidak ditemukan.');
    final order = await orderById(orderId);
    if (order == null) throw Exception('Pesanan tidak ditemukan.');
    final existing = await debtForOrder(orderId);
    if (existing != null && existing['status'] == 'open') {
      throw Exception('Pesanan ini sudah punya hutang yang belum lunas.');
    }
    final id = newId();
    await _store.insert('debts', {
      'id': id,
      'customer_id': customerId,
      'order_id': orderId,
      'total_minor': totalMinor,
      'paid_minor': 0,
      'due_date': dateOnlyIso(dueDate),
      'status': 'open',
      'created_at': nowIso(),
    });
    return id;
  }

  /// Records one installment. The installment is also a payment
  /// on the order itself, so the order flips to paid exactly
  /// when the debt is settled, and finance reports count the
  /// money when it actually arrives.
  Future<void> recordDebtPayment(
    String debtId, {
    required int amountMinor,
    required String method,
    String? note,
  }) async {
    final debt = await _store.byId('debts', debtId);
    if (debt == null) throw Exception('Hutang tidak ditemukan.');
    if (debt['status'] != 'open') {
      throw Exception('Hutang ini sudah lunas.');
    }
    if (amountMinor <= 0) {
      throw Exception('Nominal cicilan harus lebih dari nol.');
    }
    if (amountMinor > debtRemaining(debt)) {
      throw Exception('Cicilan melebihi sisa hutang.');
    }
    await recordPayment(
      debt['order_id'] as String,
      method,
      amountMinor,
      debtNote: note,
    );
  }

  // ---- reservations ----
  Future<List<Map<String, dynamic>>> reservationsForTable(
    String tableId,
  ) async {
    return _store.whereEq(
      'reservations',
      'table_id',
      tableId,
      orderBy: 'reserved_at',
    );
  }

  /// Booked reservations whose start falls today, local date.
  /// Used for the reserved marker on table cards.
  Future<List<Map<String, dynamic>>> todaysReservations() async {
    final now = DateTime.now();
    final rows = await _store.list('reservations', orderBy: 'reserved_at');
    return rows.where((r) {
      if (r['status'] != 'booked') return false;
      final at = DateTime.tryParse(r['reserved_at'] as String? ?? '');
      if (at == null) return false;
      final local = at.toLocal();
      return local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
    }).toList();
  }

  /// Booked or seated reservations from today onward, soonest
  /// first. Past reservations are not shown: they are history,
  /// not upcoming work.
  Future<List<Map<String, dynamic>>> upcomingReservations() async {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final rows = await _store.list('reservations', orderBy: 'reserved_at');
    return rows.where((r) {
      if (r['status'] != 'booked' && r['status'] != 'seated') return false;
      final at = DateTime.tryParse(r['reserved_at'] as String? ?? '');
      if (at == null) return false;
      return !at.isBefore(startOfToday);
    }).toList();
  }

  /// Creates a reservation after a plain overlap check against
  /// booked reservations for the same table. Reservations that
  /// only touch end to start do not conflict.
  Future<String> createReservation({
    required String tableId,
    required String customerName,
    String? phone,
    required int partySize,
    required DateTime reservedAt,
    int durationMinutes = 120,
    String? note,
  }) async {
    final name = customerName.trim();
    if (name.isEmpty) throw Exception('Nama pelanggan wajib diisi.');
    if (partySize <= 0) {
      throw Exception('Jumlah tamu harus lebih dari nol.');
    }
    if (durationMinutes <= 0) {
      throw Exception('Durasi harus lebih dari nol.');
    }
    final table = await _store.byId('tables', tableId);
    if (table == null) throw Exception('Meja tidak ditemukan.');
    for (final existing in await reservationsForTable(tableId)) {
      if (existing['status'] != 'booked') continue;
      final at = DateTime.tryParse(existing['reserved_at'] as String? ?? '');
      if (at == null) continue;
      if (reservationsOverlap(
        reservedAt,
        durationMinutes,
        at,
        intVal(existing['duration_minutes'], 120),
      )) {
        throw Exception('Meja sudah dipesan pada jam tersebut.');
      }
    }
    final id = newId();
    await _store.insert('reservations', {
      'id': id,
      'table_id': tableId,
      'customer_name': name,
      'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
      'party_size': partySize,
      'reserved_at': reservedAt.toIso8601String(),
      'duration_minutes': durationMinutes,
      'status': 'booked',
      'note': (note ?? '').trim().isEmpty ? null : note!.trim(),
      'created_at': nowIso(),
    });
    return id;
  }

  Future<void> updateReservationStatus(String id, String status) async {
    const allowed = ['booked', 'seated', 'cancelled'];
    if (!allowed.contains(status)) {
      throw Exception('Status reservasi tidak dikenal.');
    }
    final row = await _store.byId('reservations', id);
    if (row == null) throw Exception('Reservasi tidak ditemukan.');
    await _store.update('reservations', id, {'status': status});
  }

  // ---- best sellers and busy hours ----
  /// Best sellers in the period, from items of non-cancelled
  /// orders created in the period. Sorted by quantity sold,
  /// then revenue.
  Future<List<Map<String, dynamic>>> topProducts({
    DateTime? from,
    DateTime? to,
    int limit = 10,
  }) async {
    final sales = await _store.list('sales');
    final validIds = <String>{};
    for (final sale in sales) {
      final id = sale['id'];
      if (id is! String) continue;
      if (sale['order_status'] == 'cancelled') continue;
      if (!_inPeriod(sale['created_at'] as String?, from, to)) continue;
      validIds.add(id);
    }
    final items = await _store.list('sale_items');
    final totals = <String, Map<String, dynamic>>{};
    for (final item in items) {
      final orderId = item['order_id'];
      if (orderId is! String || !validIds.contains(orderId)) continue;
      final menuId = item['menu_item_id'] as String?;
      final name = item['item_name'] as String? ?? '';
      final key = '${menuId ?? ''}\u0000$name';
      final qty = intVal(item['quantity']);
      final value = intVal(item['price_minor']) * qty;
      final current = totals[key];
      if (current == null) {
        totals[key] = {
          'menu_item_id': menuId,
          'name': name,
          'qty': qty,
          'value': value,
        };
      } else {
        current['qty'] = intVal(current['qty']) + qty;
        current['value'] = intVal(current['value']) + value;
      }
    }
    final rows = totals.values.toList()
      ..sort(
        (a, b) => intVal(b['qty']).compareTo(intVal(a['qty'])) != 0
            ? intVal(b['qty']).compareTo(intVal(a['qty']))
            : intVal(b['value']).compareTo(intVal(a['value'])),
      );
    return rows.take(limit).toList();
  }

  /// One bucket per hour of the day (0 to 23, local time of the
  /// phone), from non-cancelled orders created in the period:
  /// how many orders started in that hour, and their total
  /// value. Hours with no orders are kept with zeroes so the
  /// chart always shows the full day.
  Future<List<Map<String, dynamic>>> salesByHour({
    DateTime? from,
    DateTime? to,
  }) async {
    final buckets = List.generate(
      24,
      (hour) => {'hour': hour, 'orders': 0, 'revenue': 0},
    );
    final sales = await _store.list('sales');
    for (final sale in sales) {
      if (sale['order_status'] == 'cancelled') continue;
      final created = sale['created_at'] as String?;
      if (!_inPeriod(created, from, to)) continue;
      final at = DateTime.tryParse(created ?? '');
      if (at == null) continue;
      final bucket = buckets[at.toLocal().hour];
      bucket['orders'] = intVal(bucket['orders']) + 1;
      bucket['revenue'] =
          intVal(bucket['revenue']) + intVal(sale['total_minor']);
    }
    return buckets;
  }

  // ---- reports ----
  bool _inPeriod(String? iso, DateTime? from, DateTime? to) {
    if (iso == null) return false;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return true;
    if (from != null && parsed.isBefore(from.toUtc())) return false;
    if (to != null && parsed.isAfter(to.toUtc())) return false;
    return true;
  }

  Future<Map<String, dynamic>> report({DateTime? from, DateTime? to}) async {
    final payments = await _store.list('sale_payments');
    final confirmed = payments
        .where(
          (p) =>
              p['status'] == 'confirmed' &&
              _inPeriod(p['paid_at'] as String?, from, to),
        )
        .toList();
    var revenue = 0;
    final orderIds = <String>{};
    final byMethodTotals = <String, int>{};
    for (final payment in confirmed) {
      revenue += intVal(payment['amount_minor']);
      final orderId = payment['order_id'];
      if (orderId is String) orderIds.add(orderId);
      final method = payment['method'] as String? ?? '';
      byMethodTotals[method] =
          (byMethodTotals[method] ?? 0) + intVal(payment['amount_minor']);
    }
    final byMethod = [
      for (final entry in byMethodTotals.entries)
        {'method': entry.key, 'total': entry.value},
    ];
    // Top items follow the selected period and never count cancelled
    // orders. Each order's items are counted once even when the order
    // has several payments.
    final sales = await _store.list('sales');
    final payableIds = <String>{};
    for (final sale in sales) {
      final id = sale['id'];
      if (id is String &&
          orderIds.contains(id) &&
          sale['order_status'] != 'cancelled') {
        payableIds.add(id);
      }
    }
    final items = await _store.list('sale_items');
    final topTotals = <String, ({int qty, int value})>{};
    for (final item in items) {
      final orderId = item['order_id'];
      if (orderId is! String || !payableIds.contains(orderId)) continue;
      final name = item['item_name'] as String? ?? '';
      final qty = intVal(item['quantity']);
      final value = intVal(item['price_minor']) * qty;
      final current = topTotals[name] ?? (qty: 0, value: 0);
      topTotals[name] = (qty: current.qty + qty, value: current.value + value);
    }
    final topEntries = topTotals.entries.toList()
      ..sort((a, b) => b.value.qty.compareTo(a.value.qty));
    final top = [
      for (final entry in topEntries.take(5))
        {'name': entry.key, 'qty': entry.value.qty, 'value': entry.value.value},
    ];
    return {
      'revenue': revenue,
      'orders': orderIds.length,
      'byMethod': byMethod,
      'top': top,
    };
  }

  /// Best sellers across non-cancelled orders, by quantity sold.
  Future<List<Map<String, dynamic>>> popularItems({int limit = 5}) async {
    final sales = await _store.list('sales');
    final validIds = <String>{};
    for (final sale in sales) {
      final id = sale['id'];
      if (id is String && sale['order_status'] != 'cancelled') {
        validIds.add(id);
      }
    }
    final items = await _store.list('sale_items');
    final totals = <String, Map<String, dynamic>>{};
    for (final item in items) {
      final orderId = item['order_id'];
      if (orderId is! String || !validIds.contains(orderId)) continue;
      final menuId = item['menu_item_id'] as String?;
      final name = item['item_name'] as String? ?? '';
      final key = '${menuId ?? ''}\u0000$name';
      final qty = intVal(item['quantity']);
      final value = intVal(item['price_minor']) * qty;
      final current = totals[key];
      if (current == null) {
        totals[key] = {
          'menu_item_id': menuId,
          'name': name,
          'qty': qty,
          'value': value,
        };
      } else {
        current['qty'] = intVal(current['qty']) + qty;
        current['value'] = intVal(current['value']) + value;
      }
    }
    final rows = totals.values.toList()
      ..sort(
        (a, b) => intVal(b['qty']).compareTo(intVal(a['qty'])) != 0
            ? intVal(b['qty']).compareTo(intVal(a['qty']))
            : intVal(b['value']).compareTo(intVal(a['value'])),
      );
    return rows.take(limit).toList();
  }

  /// Full transaction rows for CSV export, newest first. Orders without
  /// payments appear once with empty payment columns; orders with
  /// several payments appear once per payment.
  Future<List<Map<String, dynamic>>> transactionRows({
    DateTime? from,
    DateTime? to,
  }) async {
    final sales = await _store.list(
      'sales',
      orderBy: 'created_at',
      descending: true,
    );
    final payments = await _store.list('sale_payments');
    final byOrder = <String, List<Map<String, dynamic>>>{};
    for (final payment in payments) {
      final orderId = payment['order_id'];
      if (orderId is String) {
        byOrder.putIfAbsent(orderId, () => []).add(payment);
      }
    }
    final rows = <Map<String, dynamic>>[];
    for (final sale in sales) {
      if (!_inPeriod(sale['created_at'] as String?, from, to) &&
          (from != null || to != null)) {
        continue;
      }
      final id = sale['id'] as String?;
      final orderPayments = id == null
          ? const <Map<String, dynamic>>[]
          : byOrder[id] ?? const <Map<String, dynamic>>[];
      if (orderPayments.isEmpty) {
        rows.add(_transactionRow(sale, null));
      } else {
        for (final payment in orderPayments) {
          rows.add(_transactionRow(sale, payment));
        }
      }
    }
    return rows;
  }

  Map<String, dynamic> _transactionRow(
    Map<String, dynamic> sale,
    Map<String, dynamic>? payment,
  ) {
    return {
      'display_number': sale['display_number'],
      'created_at': sale['created_at'],
      'order_type': sale['order_type'],
      'order_status': sale['order_status'],
      'payment_status': sale['payment_status'],
      'total_minor': sale['total_minor'],
      'method': payment?['method'],
      'amount_minor': payment?['amount_minor'],
      'pay_status': payment?['status'],
      'paid_at': payment?['paid_at'],
    };
  }

  // ---- kitchen, table moves, split and merge ----
  Future<void> setKitchenStatus(String orderId, String status) async {
    const allowed = ['new', 'preparing', 'ready', 'done'];
    if (!allowed.contains(status)) return;
    await _store.update('sales', orderId, {
      'kitchen_status': status,
      'updated_at': nowIso(),
    });
  }

  Future<void> moveOrderToTable(String orderId, String? tableId) async {
    await _store.update('sales', orderId, {
      'table_id': tableId,
      'updated_at': nowIso(),
    });
  }

  Future<void> cancelOrderItem(String orderItemId, String reason) async {
    final rows = await _store.whereEq('sale_items', 'id', orderItemId);
    if (rows.isEmpty) return;
    final item = rows.first;
    final orderId = item['order_id'] as String;
    final order = await orderById(orderId);
    if (order == null) return;
    if (order['order_status'] == 'completed' ||
        order['order_status'] == 'cancelled') {
      throw Exception('Pesanan sudah selesai dan tidak bisa diubah.');
    }
    final menuId = item['menu_item_id'] as String?;
    if (menuId != null) {
      final menu = await _store.byId('products', menuId);
      if (menu != null && intVal(menu['stock_tracking']) == 1) {
        final qty = intVal(item['quantity']);
        await _store.update('products', menuId, {
          'stock_quantity': intVal(menu['stock_quantity']) + qty,
        });
        await _insertStockMovement(
          menuId,
          qty,
          'item_cancelled:$reason',
          orderId,
        );
      }
    }
    await _store.delete('sale_items', orderItemId);
    await _recalcTotals(orderId);
  }

  /// Split selected order items into a new order for the same table
  /// and customer. Totals of both orders are recalculated.
  Future<String> splitOrder(String orderId, List<String> orderItemIds) async {
    final order = await orderById(orderId);
    if (order == null) throw Exception('Pesanan tidak ditemukan.');
    final items = await orderItems(orderId);
    final moving = items
        .where((i) => orderItemIds.contains(i['id'] as String))
        .toList();
    if (moving.isEmpty || moving.length >= items.length) {
      throw Exception('Pilih sebagian item untuk dipisah.');
    }
    final display = await _nextDisplayNumber();
    final newOrderId = newId();
    await _store.insert('sales', {
      'id': newOrderId,
      'display_number': display,
      'order_type': order['order_type'],
      'customer_id': order['customer_id'],
      'table_id': order['table_id'],
      'guest_count': order['guest_count'],
      'order_status': order['order_status'],
      'payment_status': 'unpaid',
      'notes': order['notes'],
      'subtotal_minor': 0,
      'tax_minor': 0,
      'total_minor': 0,
      'created_at': nowIso(),
      'updated_at': nowIso(),
      'cancel_reason': null,
      'service_minor': 0,
      'discount_minor': 0,
      'cashier_name': null,
      'outlet_id': null,
      'kitchen_status': 'new',
      'split_group': null,
    });
    for (final item in moving) {
      final itemId = item['id'];
      if (itemId is String) {
        await _store.update('sale_items', itemId, {'order_id': newOrderId});
      }
    }
    await _recalcTotals(orderId);
    await _recalcTotals(newOrderId);
    return newOrderId;
  }

  /// Merge a source order into a target order: items move, the
  /// source order is cancelled without returning stock (the items
  /// are still being served under the target order).
  Future<void> mergeOrders(String sourceId, String targetId) async {
    if (sourceId == targetId) return;
    final items = await orderItems(sourceId);
    for (final item in items) {
      final itemId = item['id'];
      if (itemId is String) {
        await _store.update('sale_items', itemId, {'order_id': targetId});
      }
    }
    await _store.update('sales', sourceId, {
      'order_status': 'cancelled',
      'cancel_reason': 'Gabung ke pesanan lain',
      'updated_at': nowIso(),
    });
    await _recalcTotals(targetId);
  }
}
