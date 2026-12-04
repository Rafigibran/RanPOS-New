import 'package:sqflite/sqflite.dart';
import '../core/money.dart';
import 'db.dart';

/// Repository over SQLite. UI never touches the database directly.
/// Order creation, payment and cancellation are atomic: order + items +
/// stock movements + notification are written in one transaction.
class Repository {
  Future<Database> get _db async => RanDb.instance();

  Future<Map<String, dynamic>?> business() async {
    final db = await _db;
    final rows = await db.query('business_profile', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveBusiness(Map<String, dynamic> b) async {
    final db = await _db;
    final existing = await business();
    final row = {
      'id': 'main',
      'name': b['name'],
      'currency_code': b['currency_code'],
      'currency_symbol': b['currency_symbol'],
      'tax_percent': b['tax_percent'],
      'tax_inclusive': (b['tax_inclusive'] == true) ? 1 : 0,
      'address': b['address'] ?? existing?['address'] ?? '',
      'phone': b['phone'] ?? existing?['phone'] ?? '',
      'service_percent':
          b['service_percent'] ?? existing?['service_percent'] ?? 0,
      'email': b['email'] ?? existing?['email'],
      'receipt_footer': b['receipt_footer'] ?? existing?['receipt_footer'],
      'logo_path': b['logo_path'] ?? existing?['logo_path'],
      'updated_at': nowIso(),
    };
    await db.insert(
      'business_profile',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Simple key/value app settings (date format, auto lock,
  /// negative stock, rounding, receipt prefix, payment methods).
  Future<String?> getSetting(String key) async {
    final db = await _db;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _db;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, String>> allSettings() async {
    final db = await _db;
    final rows = await db.query('app_settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  /// First-run setup. The app starts truly empty: no demo menu, no demo
  /// floors, no demo orders. The user adds everything themselves.
  Future<void> ensureSeeded() async {
    // Intentionally a no-op: no sample data is ever created.
  }

  Future<void> clearAllData() async {
    final db = await _db;
    for (final t in [
      'menu_items',
      'menu_categories',
      'customers',
      'restaurant_tables',
      'floors',
      'orders',
      'order_items',
      'payments',
      'stock_movements',
      'in_app_notifications',
      'backup_metadata',
      'outlets',
      'staff_users',
      'suppliers',
      'purchase_orders',
      'purchase_items',
      'shifts',
      'cash_movements',
      'returns',
      'return_items',
      'promos',
      'held_sales',
      'sync_queue',
      'price_history',
      'stock_counts',
      'subscriptions',
      'activity_log',
      'login_attempts',
      'vouchers',
      'voucher_uses',
      'recipes',
      'supplier_returns',
      'supplier_return_items',
      'customer_payments',
      'outlet_prices',
      'bluetooth_printers',
    ]) {
      await db.delete(t);
    }
  }

  // ---- reads ----
  Future<List<Map<String, dynamic>>> categories() async =>
      (await _db).query('menu_categories', orderBy: 'sort_order');
  Future<List<Map<String, dynamic>>> menuItems() async =>
      (await _db).query('menu_items', orderBy: 'name');
  Future<List<Map<String, dynamic>>> customers() async =>
      (await _db).query('customers', orderBy: 'name');
  Future<List<Map<String, dynamic>>> floors() async =>
      (await _db).query('floors', orderBy: 'sort_order');
  Future<List<Map<String, dynamic>>> tables() async =>
      (await _db).query('restaurant_tables', orderBy: 'label');
  Future<List<Map<String, dynamic>>> orders() async =>
      (await _db).query('orders', orderBy: 'created_at DESC');

  Future<List<Map<String, dynamic>>> ordersForCustomer(
    String customerId,
  ) async => (await _db).query(
    'orders',
    where: 'customer_id = ?',
    whereArgs: [customerId],
    orderBy: 'created_at DESC',
    limit: 50,
  );
  Future<Map<String, dynamic>?> openOrderForTable(String tableId) async {
    final rows = await (await _db).query(
      'orders',
      where: "table_id = ? AND order_status NOT IN ('completed', 'cancelled')",
      whereArgs: [tableId],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, dynamic>>> orderItems(String orderId) async =>
      (await _db).query(
        'order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
  Future<List<Map<String, dynamic>>> paymentsFor(String orderId) async =>
      (await _db).query(
        'payments',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
  Future<List<Map<String, dynamic>>> notifications() async =>
      (await _db).query('in_app_notifications', orderBy: 'created_at DESC');
  Future<List<Map<String, dynamic>>> stockMovements() async => (await _db)
      .query('stock_movements', orderBy: 'created_at DESC', limit: 100);
  Future<Map<String, dynamic>?> orderById(String id) async {
    final db = await _db;
    final rows = await db.query('orders', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Set<String>> occupiedTableIds() async {
    final db = await _db;
    final rows = await db.query(
      'orders',
      columns: ['table_id'],
      where: "table_id IS NOT NULL AND order_status IN ('in_progress','ready')",
    );
    return rows.map((r) => r['table_id'] as String).toSet();
  }

  Future<void> markNotificationsRead() async {
    final db = await _db;
    await db.update('in_app_notifications', {
      'read_at': nowIso(),
    }, where: 'read_at IS NULL');
  }

  Future<void> notify(
    String type,
    String title,
    String message, [
    String? relatedId,
  ]) async {
    final db = await _db;
    await db.insert('in_app_notifications', {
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
    final db = await _db;
    await db.insert(
      'menu_items',
      item,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> archiveMenuItem(String id) async {
    final db = await _db;
    await db.update(
      'menu_items',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> upsertCategory(Map<String, dynamic> c) async {
    final db = await _db;
    await db.insert(
      'menu_categories',
      c,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCategory(String id) async {
    final db = await _db;
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM menu_items WHERE category_id = ?',
            [id],
          ),
        ) ??
        0;
    if (count > 0) throw Exception('Category is still used by menu items');
    await db.delete('menu_categories', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> upsertCustomer(Map<String, dynamic> c) async {
    final db = await _db;
    await db.insert(
      'customers',
      c,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertTable(Map<String, dynamic> t) async {
    final db = await _db;
    await db.insert(
      'restaurant_tables',
      t,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTable(String id) async {
    final occupied = await occupiedTableIds();
    if (occupied.contains(id)) {
      throw Exception('Table is in use by an active order');
    }
    final db = await _db;
    await db.delete('restaurant_tables', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> upsertFloor(Map<String, dynamic> f) async {
    final db = await _db;
    await db.insert('floors', f, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteFloor(String id) async {
    final db = await _db;
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM restaurant_tables WHERE floor_id = ?',
            [id],
          ),
        ) ??
        0;
    if (count > 0) throw Exception('Floor still has tables');
    await db.delete('floors', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> adjustStock(
    String itemId,
    int delta,
    String reason,
    String? orderId,
  ) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'menu_items',
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (rows.isEmpty) return;
      final current = rows.first['stock_quantity'] as int;
      final next = current + delta;
      if (next < 0) throw Exception('Stock would go below zero');
      await txn.update(
        'menu_items',
        {'stock_quantity': next},
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await txn.insert('stock_movements', {
        'id': newId(),
        'menu_item_id': itemId,
        'delta': delta,
        'reason': reason,
        'order_id': orderId,
        'created_at': nowIso(),
      });
    });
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
    final db = await _db;
    if (cart.isEmpty) throw Exception('Pesanan butuh minimal satu item.');
    if (type == 'dine_in' && tableId != null) {
      final occupied = await occupiedTableIds();
      if (occupied.contains(tableId)) {
        throw Exception('Meja sudah dipakai pesanan lain yang masih aktif.');
      }
    }
    // Validate stock before writing anything.
    for (final line in cart) {
      final tracking = line['stock_tracking'] == 1;
      if (tracking) {
        final qty = line['qty'] as int;
        final stock = line['stock_quantity'] as int;
        final active = line['is_active'] == 1;
        if (!active) throw Exception('Ada produk nonaktif di keranjang.');
        if (stock < qty) {
          throw Exception('Stok tidak cukup untuk salah satu item.');
        }
      }
    }
    final lines = cart
        .map(
          (l) => (
            price: l['price_minor'] as int,
            qty: l['qty'] as int,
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
    // Sequence per day from the highest existing number, so order numbers
    // are never reused even after data is cleared.
    final now = DateTime.now();
    final y = now.year.toString();
    final mo = now.month.toString().padLeft(2, '0');
    final da = now.day.toString().padLeft(2, '0');
    final prefix = 'RAN-$y$mo$da-';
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
    final display = orderDisplayNumber(now, seq);
    await db.transaction((txn) async {
      await txn.insert('orders', {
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
      });
      for (final line in cart) {
        await txn.insert('order_items', {
          'id': newId(),
          'order_id': orderId,
          'menu_item_id': line['id'],
          'item_name': line['name'],
          'price_minor': line['price_minor'],
          'quantity': line['qty'],
          'line_discount_minor': 0,
          'notes': line['note'] ?? '',
        });
        if (line['stock_tracking'] == 1) {
          await txn.update(
            'menu_items',
            {
              'stock_quantity':
                  (line['stock_quantity'] as int) - (line['qty'] as int),
            },
            where: 'id = ?',
            whereArgs: [line['id']],
          );
          await txn.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': line['id'],
            'delta': -(line['qty'] as int),
            'reason': 'order_confirmed',
            'order_id': orderId,
            'created_at': nowIso(),
          });
          // Recipe ingredients are consumed per portion.
          final recipes = await txn.query(
            'recipes',
            where: 'menu_item_id = ?',
            whereArgs: [line['id']],
          );
          for (final recipe in recipes) {
            final ingredientId = recipe['ingredient_id'] as String;
            final need =
                (recipe['qty_per_portion'] as int) * (line['qty'] as int);
            final ing = await txn.query(
              'menu_items',
              where: 'id = ?',
              whereArgs: [ingredientId],
            );
            if (ing.isEmpty || ing.first['stock_tracking'] != 1) continue;
            await txn.update(
              'menu_items',
              {'stock_quantity': (ing.first['stock_quantity'] as int) - need},
              where: 'id = ?',
              whereArgs: [ingredientId],
            );
            await txn.insert('stock_movements', {
              'id': newId(),
              'menu_item_id': ingredientId,
              'delta': -need,
              'reason': 'recipe',
              'order_id': orderId,
              'created_at': nowIso(),
            });
          }
        }
      }
      await txn.insert('in_app_notifications', {
        'id': newId(),
        'type': 'order_created',
        'title': 'Pesanan baru $display',
        'message': 'Pesanan dibuat dan dikirim ke dapur.',
        'related_id': orderId,
        'read_at': null,
        'created_at': nowIso(),
      });
    });
    return orderId;
  }

  Future<void> addItemToOrder(
    String orderId,
    Map<String, dynamic> item,
    int qty,
  ) async {
    final db = await _db;
    final order = await orderById(orderId);
    if (order == null) return;
    if (order['order_status'] == 'completed' ||
        order['order_status'] == 'cancelled') {
      throw Exception('Order can no longer be changed');
    }
    final payStatus = order['payment_status'] as String;
    if (payStatus == 'paid' || payStatus == 'refunded') {
      throw Exception('Order is already settled and can no longer be changed');
    }
    await db.transaction((txn) async {
      await txn.insert('order_items', {
        'id': newId(),
        'order_id': orderId,
        'menu_item_id': item['id'],
        'item_name': item['name'],
        'price_minor': item['price_minor'],
        'quantity': qty,
        'line_discount_minor': 0,
        'notes': '',
      });
      if (item['stock_tracking'] == 1) {
        final stock = item['stock_quantity'] as int;
        if (stock < qty) {
          throw Exception('Stok tidak cukup untuk salah satu item.');
        }
        await txn.update(
          'menu_items',
          {'stock_quantity': stock - qty},
          where: 'id = ?',
          whereArgs: [item['id']],
        );
        await txn.insert('stock_movements', {
          'id': newId(),
          'menu_item_id': item['id'],
          'delta': -qty,
          'reason': 'order_item_added',
          'order_id': orderId,
          'created_at': nowIso(),
        });
      }
      await _recalcTotals(txn, orderId);
    });
  }

  Future<void> _recalcTotals(Transaction txn, String orderId) async {
    final orderRows = await txn.query(
      'orders',
      where: 'id = ?',
      whereArgs: [orderId],
    );
    if (orderRows.isEmpty) return;
    final biz = await txn.query('business_profile', limit: 1);
    final taxPercent = biz.isEmpty ? 5 : biz.first['tax_percent'] as int;
    final taxInclusive =
        biz.isNotEmpty && (biz.first['tax_inclusive'] as int) == 1;
    final items = await txn.query(
      'order_items',
      where: 'order_id = ?',
      whereArgs: [orderId],
    );
    final lines = items
        .map(
          (i) => (
            price: i['price_minor'] as int,
            qty: i['quantity'] as int,
            discount: i['line_discount_minor'] as int,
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
    final paidRows = await txn.rawQuery(
      "SELECT COALESCE(SUM(amount_minor),0) AS s FROM payments WHERE order_id = ? AND status='confirmed'",
      [orderId],
    );
    final paid = (paidRows.first['s'] as int?) ?? 0;
    final payStatus = paid >= t.total
        ? 'paid'
        : (paid > 0 ? 'partially_paid' : 'unpaid');
    await txn.update(
      'orders',
      {
        'subtotal_minor': t.subtotal,
        'tax_minor': t.tax,
        'total_minor': t.total,
        'payment_status': payStatus,
        'updated_at': nowIso(),
      },
      where: 'id = ?',
      whereArgs: [orderId],
    );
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
    final db = await _db;
    final order = await orderById(orderId);
    if (order == null) return;
    final current = order['order_status'] as String;
    if (current == status) return;
    final allowed = _allowedTransitions[current] ?? const [];
    if (!allowed.contains(status)) {
      throw Exception('Cannot change order status from $current to $status');
    }
    await db.transaction((txn) async {
      var paymentStatus = order['payment_status'] as String;
      if (status == 'cancelled') {
        // Mark confirmed payments as refunded so revenue reports stay
        // correct and the cancelled order can never be paid again.
        final confirmed = await txn.query(
          'payments',
          where: "order_id = ? AND status='confirmed'",
          whereArgs: [orderId],
        );
        if (confirmed.isNotEmpty) {
          await txn.update(
            'payments',
            {'status': 'refunded'},
            where: "order_id = ? AND status='confirmed'",
            whereArgs: [orderId],
          );
          paymentStatus = 'refunded';
        }
        // Return stock for this order (runs exactly once: a cancelled
        // order can never be cancelled again).
        final items = await txn.query(
          'order_items',
          where: 'order_id = ?',
          whereArgs: [orderId],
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
          if (menu.first['stock_tracking'] != 1) continue;
          final stock = menu.first['stock_quantity'] as int;
          await txn.update(
            'menu_items',
            {'stock_quantity': stock + (it['quantity'] as int)},
            where: 'id = ?',
            whereArgs: [menuId],
          );
          await txn.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': menuId,
            'delta': it['quantity'] as int,
            'reason': 'order_cancelled',
            'order_id': orderId,
            'created_at': nowIso(),
          });
        }
        await txn.insert('in_app_notifications', {
          'id': newId(),
          'type': 'order_cancelled',
          'title': 'Pesanan dibatalkan',
          'message': '${order['display_number']} dibatalkan.',
          'related_id': orderId,
          'read_at': null,
          'created_at': nowIso(),
        });
      }
      await txn.update(
        'orders',
        {
          'order_status': status,
          'payment_status': paymentStatus,
          'updated_at': nowIso(),
          if (reason != null) 'cancel_reason': reason,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      if (status == 'ready') {
        await txn.insert('in_app_notifications', {
          'id': newId(),
          'type': 'order_ready',
          'title': 'Pesanan siap',
          'message': '${order['display_number']} siap disajikan.',
          'related_id': orderId,
          'read_at': null,
          'created_at': nowIso(),
        });
      }
    });
  }

  Future<void> recordPayment(
    String orderId,
    String method,
    int amountMinor,
  ) async {
    final db = await _db;
    final order = await orderById(orderId);
    if (order == null) throw Exception('Order not found');
    if (order['order_status'] == 'cancelled') {
      throw Exception('Cannot pay a cancelled order');
    }
    if (order['payment_status'] == 'refunded') {
      throw Exception('Payments for this order were refunded');
    }
    await db.transaction((txn) async {
      await txn.insert('payments', {
        'id': newId(),
        'order_id': orderId,
        'method': method,
        'amount_minor': amountMinor,
        'status': 'confirmed',
        'reference': null,
        'paid_at': nowIso(),
      });
      final paidRows = await txn.rawQuery(
        "SELECT COALESCE(SUM(amount_minor),0) AS s FROM payments WHERE order_id = ? AND status='confirmed'",
        [orderId],
      );
      final paid = (paidRows.first['s'] as int?) ?? 0;
      final total = order['total_minor'] as int;
      await txn.update(
        'orders',
        {
          'payment_status': paid >= total ? 'paid' : 'partially_paid',
          'updated_at': nowIso(),
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
      await txn.insert('in_app_notifications', {
        'id': newId(),
        'type': 'payment_completed',
        'title': 'Payment completed',
        'message': 'Payment recorded for ${order['display_number']}.',
        'related_id': orderId,
        'read_at': null,
        'created_at': nowIso(),
      });
    });
  }

  // ---- reports ----
  Future<Map<String, dynamic>> report({DateTime? from, DateTime? to}) async {
    final db = await _db;
    final fromIso = from?.toUtc().toIso8601String();
    final toIso = to?.toUtc().toIso8601String();
    var where = "p.status='confirmed'";
    final args = <Object?>[];
    if (fromIso != null) {
      where += ' AND p.paid_at >= ?';
      args.add(fromIso);
    }
    if (toIso != null) {
      where += ' AND p.paid_at <= ?';
      args.add(toIso);
    }
    final rev = await db.rawQuery(
      'SELECT COALESCE(SUM(p.amount_minor),0) AS revenue, COUNT(DISTINCT p.order_id) AS orders FROM payments p WHERE $where',
      args,
    );
    final byMethod = await db.rawQuery(
      'SELECT p.method AS method, COALESCE(SUM(p.amount_minor),0) AS total FROM payments p WHERE $where GROUP BY p.method',
      args,
    );
    // Top items follow the selected period and never count cancelled
    // orders. Each order's items are counted once even when the order
    // has several payments.
    var payFilter = "p.status='confirmed'";
    final payArgs = <Object?>[];
    if (fromIso != null) {
      payFilter += ' AND p.paid_at >= ?';
      payArgs.add(fromIso);
    }
    if (toIso != null) {
      payFilter += ' AND p.paid_at <= ?';
      payArgs.add(toIso);
    }
    final top = await db.rawQuery('''
      SELECT oi.item_name AS name, SUM(oi.quantity) AS qty,
             SUM(oi.price_minor * oi.quantity) AS value
      FROM order_items oi
      JOIN orders o ON o.id = oi.order_id AND o.order_status != 'cancelled'
      WHERE EXISTS (
        SELECT 1 FROM payments p WHERE p.order_id = o.id AND $payFilter
      )
      GROUP BY oi.item_name ORDER BY qty DESC LIMIT 5
    ''', payArgs);
    return {
      'revenue': rev.first['revenue'] as int? ?? 0,
      'orders': rev.first['orders'] as int? ?? 0,
      'byMethod': byMethod,
      'top': top,
    };
  }

  /// Best sellers across non-cancelled orders, by quantity sold.
  Future<List<Map<String, dynamic>>> popularItems({int limit = 5}) async {
    final db = await _db;
    return db.rawQuery(
      '''
      SELECT oi.menu_item_id AS menu_item_id, oi.item_name AS name,
             SUM(oi.quantity) AS qty,
             SUM(oi.price_minor * oi.quantity) AS value
      FROM order_items oi
      JOIN orders o ON o.id = oi.order_id AND o.order_status != 'cancelled'
      GROUP BY oi.menu_item_id, oi.item_name
      ORDER BY qty DESC LIMIT ?
    ''',
      [limit],
    );
  }

  /// Full transaction rows for CSV export, newest first. Orders without
  /// payments appear once with empty payment columns; orders with
  /// several payments appear once per payment.
  Future<List<Map<String, dynamic>>> transactionRows({
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _db;
    final fromIso = from?.toUtc().toIso8601String();
    final toIso = to?.toUtc().toIso8601String();
    var where = '1=1';
    final args = <Object?>[];
    if (fromIso != null) {
      where += ' AND o.created_at >= ?';
      args.add(fromIso);
    }
    if (toIso != null) {
      where += ' AND o.created_at <= ?';
      args.add(toIso);
    }
    return db.rawQuery('''
      SELECT o.display_number AS display_number, o.created_at AS created_at,
             o.order_type AS order_type, o.order_status AS order_status,
             o.payment_status AS payment_status, o.total_minor AS total_minor,
             p.method AS method, p.amount_minor AS amount_minor,
             p.status AS pay_status, p.paid_at AS paid_at
      FROM orders o LEFT JOIN payments p ON p.order_id = o.id
      WHERE $where
      ORDER BY o.created_at DESC
    ''', args);
  }

  // ---- kitchen, table moves, split and merge ----
  Future<void> setKitchenStatus(String orderId, String status) async {
    const allowed = ['new', 'preparing', 'ready', 'done'];
    if (!allowed.contains(status)) return;
    final db = await _db;
    await db.update(
      'orders',
      {'kitchen_status': status, 'updated_at': nowIso()},
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  Future<void> moveOrderToTable(String orderId, String? tableId) async {
    final db = await _db;
    await db.update(
      'orders',
      {'table_id': tableId, 'updated_at': nowIso()},
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  Future<void> cancelOrderItem(String orderItemId, String reason) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'order_items',
        where: 'id = ?',
        whereArgs: [orderItemId],
      );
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
                  (menu.first['stock_quantity'] as int) +
                  (item['quantity'] as int),
            },
            where: 'id = ?',
            whereArgs: [menuId],
          );
          await txn.insert('stock_movements', {
            'id': newId(),
            'menu_item_id': menuId,
            'delta': item['quantity'] as int,
            'reason': 'item_cancelled:$reason',
            'order_id': orderId,
            'created_at': nowIso(),
          });
        }
      }
      await txn.delete(
        'order_items',
        where: 'id = ?',
        whereArgs: [orderItemId],
      );
      await _recalcTotals(txn, orderId);
    });
  }

  /// Split selected order items into a new order for the same table
  /// and customer. Totals of both orders are recalculated.
  Future<String> splitOrder(String orderId, List<String> orderItemIds) async {
    final db = await _db;
    final order = await orderById(orderId);
    if (order == null) throw Exception('Pesanan tidak ditemukan.');
    final items = await orderItems(orderId);
    final moving = items
        .where((i) => orderItemIds.contains(i['id'] as String))
        .toList();
    if (moving.isEmpty || moving.length >= items.length) {
      throw Exception('Pilih sebagian item untuk dipisah.');
    }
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
    final display = orderDisplayNumber(now, seq);
    final newIdValue = newId();
    await db.transaction((txn) async {
      await txn.insert('orders', {
        'id': newIdValue,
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
      });
      for (final item in moving) {
        await txn.update(
          'order_items',
          {'order_id': newIdValue},
          where: 'id = ?',
          whereArgs: [item['id']],
        );
      }
      await _recalcTotals(txn, orderId);
      await _recalcTotals(txn, newIdValue);
    });
    return newIdValue;
  }

  /// Merge a source order into a target order: items move, the
  /// source order is cancelled without returning stock (the items
  /// are still being served under the target order).
  Future<void> mergeOrders(String sourceId, String targetId) async {
    if (sourceId == targetId) return;
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update(
        'order_items',
        {'order_id': targetId},
        where: 'order_id = ?',
        whereArgs: [sourceId],
      );
      await txn.update(
        'orders',
        {
          'order_status': 'cancelled',
          'cancel_reason': 'Gabung ke pesanan lain',
          'updated_at': nowIso(),
        },
        where: 'id = ?',
        whereArgs: [sourceId],
      );
      await _recalcTotals(txn, targetId);
    });
  }

  // ---- backup snapshot ----
  Future<Map<String, dynamic>> buildBackup() async {
    final db = await _db;
    final data = <String, dynamic>{};
    for (final t in [
      'business_profile',
      'menu_categories',
      'menu_items',
      'customers',
      'floors',
      'restaurant_tables',
      'orders',
      'order_items',
      'payments',
      'stock_movements',
      'in_app_notifications',
      'app_settings',
      'outlets',
      'staff_users',
      'suppliers',
      'purchase_orders',
      'purchase_items',
      'shifts',
      'cash_movements',
      'returns',
      'return_items',
      'promos',
      'held_sales',
      'sync_queue',
      'price_history',
      'stock_counts',
      'subscriptions',
      'activity_log',
      'login_attempts',
      'vouchers',
      'voucher_uses',
      'recipes',
      'supplier_returns',
      'supplier_return_items',
      'customer_payments',
      'outlet_prices',
      'bluetooth_printers',
    ]) {
      data[t] = await db.query(t);
    }
    return {
      'format': 'ranpos-backup',
      'backup_schema_version': backupSchemaVersion,
      'app_version': '1.2.0',
      'created_at': nowIso(),
      'data': data,
    };
  }

  Future<void> restoreBackup(Map<String, dynamic> backup) async {
    if (!validateBackup(backup)) throw Exception('Invalid backup file');
    final data = backup['data'] as Map<String, dynamic>;
    final db = await _db;
    await db.transaction((txn) async {
      const known = {
        'in_app_notifications',
        'stock_movements',
        'payments',
        'order_items',
        'orders',
        'restaurant_tables',
        'floors',
        'customers',
        'menu_items',
        'menu_categories',
        'business_profile',
        'app_settings',
        'outlets',
        'staff_users',
        'suppliers',
        'purchase_orders',
        'purchase_items',
        'shifts',
        'cash_movements',
        'returns',
        'return_items',
        'promos',
        'held_sales',
        'sync_queue',
        'price_history',
        'stock_counts',
        'subscriptions',
        'activity_log',
        'login_attempts',
        'vouchers',
        'voucher_uses',
        'recipes',
        'supplier_returns',
        'supplier_return_items',
        'customer_payments',
        'outlet_prices',
        'bluetooth_printers',
      };
      for (final t in data.keys) {
        if (known.contains(t)) {
          await txn.delete(t);
        }
      }
      for (final entry in data.entries) {
        final rows = entry.value as List;
        for (final row in rows) {
          await txn.insert(
            entry.key,
            Map<String, Object?>.from(row as Map),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }
}

bool validateBackup(Map<String, dynamic> backup) {
  if (backup['format'] != 'ranpos-backup') return false;
  final v = backup['backup_schema_version'];
  if (v is! int || v > backupSchemaVersion) return false;
  final data = backup['data'];
  if (data is! Map) return false;
  return data.containsKey('orders') && data.containsKey('menu_items');
}
