import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

const uuidGen = Uuid();
const backupSchemaVersion = 3;

/// Local SQLite database, the single source of truth for operations.
/// Supabase is a sync target, never a blocker: when it is not
/// configured the app works fully offline on this database.
class RanDb {
  static Database? _db;

  static Future<Database> instance() async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'ranpos.db'),
      version: 3,
      onCreate: (db, version) async {
        await _createV1(db);
        await _createV2(db);
        await _createV3(db);
        await _addColumnsV2(db);
        await _addColumnsV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createV2(db);
          await _addColumnsV2(db);
        }
        if (oldVersion < 3) {
          await _createV3(db);
          await _addColumnsV3(db);
        }
      },
    );
    return _db!;
  }

  static Future<void> _addColumnsV2(Database db) async {
    Future<void> add(String table, String column, String ddl) async {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      final exists = rows.any((r) => r['name'] == column);
      if (!exists) {
        await db.execute('ALTER TABLE $table ADD COLUMN $column $ddl');
      }
    }

    await add('menu_items', 'brand', 'TEXT');
    await add('menu_items', 'barcode', 'TEXT');
    await add('menu_items', 'unit', "TEXT DEFAULT 'pcs'");
    await add('menu_items', 'cost_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('menu_items', 'wholesale_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('menu_items', 'variant_name', 'TEXT');
    await add('menu_items', 'photo_path', 'TEXT');
    await add('customers', 'group_name', 'TEXT');
    await add('customers', 'points', 'INTEGER NOT NULL DEFAULT 0');
    await add('customers', 'credit_limit_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('customers', 'debt_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('orders', 'service_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('orders', 'discount_minor', 'INTEGER NOT NULL DEFAULT 0');
    await add('orders', 'cashier_name', 'TEXT');
    await add('orders', 'outlet_id', 'TEXT');
    await add('orders', 'sync_status', "TEXT NOT NULL DEFAULT 'pending'");
    await add('orders', 'idempotency_key', 'TEXT');
    await add(
      'business_profile',
      'service_percent',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await add('business_profile', 'email', 'TEXT');
    await add('business_profile', 'receipt_footer', 'TEXT');
    await add('business_profile', 'logo_path', 'TEXT');
  }

  static Future<void> _addColumnsV3(Database db) async {
    Future<void> add(String table, String column, String ddl) async {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      final exists = rows.any((r) => r['name'] == column);
      if (!exists) {
        await db.execute('ALTER TABLE $table ADD COLUMN $column $ddl');
      }
    }

    await add('staff_users', 'password_hash', 'TEXT');
    await add('staff_users', 'failed_attempts', 'INTEGER NOT NULL DEFAULT 0');
    await add('staff_users', 'locked_until', 'TEXT');
    await add('menu_items', 'batch_no', 'TEXT');
    await add('menu_items', 'lot_no', 'TEXT');
    await add('menu_items', 'expiry_date', 'TEXT');
    await add('menu_items', 'location', 'TEXT');
    await add(
      'menu_items',
      'customer_price_minor',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await add('menu_items', 'qty_price_json', 'TEXT');
    await add('orders', 'kitchen_status', "TEXT NOT NULL DEFAULT 'new'");
    await add('orders', 'split_group', 'TEXT');
    await add('restaurant_tables', 'merged_into_id', 'TEXT');
  }

  static Future<void> _createV3(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS activity_log(id TEXT PRIMARY KEY, actor_name TEXT NOT NULL, actor_role TEXT, action TEXT NOT NULL, detail TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS login_attempts(id TEXT PRIMARY KEY, staff_id TEXT, identifier TEXT NOT NULL, success INTEGER NOT NULL, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS vouchers(id TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL, kind TEXT NOT NULL, value INTEGER NOT NULL, min_purchase_minor INTEGER NOT NULL DEFAULT 0, customer_id TEXT, usage_limit INTEGER, used_count INTEGER NOT NULL DEFAULT 0, expires_at TEXT, is_active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS voucher_uses(id TEXT PRIMARY KEY, voucher_id TEXT NOT NULL, customer_id TEXT, order_id TEXT, amount_minor INTEGER NOT NULL, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS recipes(id TEXT PRIMARY KEY, menu_item_id TEXT NOT NULL, ingredient_id TEXT NOT NULL, qty_per_portion INTEGER NOT NULL, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS supplier_returns(id TEXT PRIMARY KEY, supplier_id TEXT NOT NULL, purchase_order_id TEXT, reason TEXT NOT NULL, total_minor INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS supplier_return_items(id TEXT PRIMARY KEY, return_id TEXT NOT NULL, menu_item_id TEXT, item_name TEXT NOT NULL, qty INTEGER NOT NULL, cost_minor INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS customer_payments(id TEXT PRIMARY KEY, customer_id TEXT NOT NULL, amount_minor INTEGER NOT NULL, method TEXT NOT NULL, note TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS outlet_prices(id TEXT PRIMARY KEY, outlet_id TEXT NOT NULL, menu_item_id TEXT NOT NULL, price_minor INTEGER NOT NULL, UNIQUE(outlet_id, menu_item_id))',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS bluetooth_printers(id TEXT PRIMARY KEY, name TEXT NOT NULL, mac_address TEXT NOT NULL UNIQUE, paper_size TEXT NOT NULL DEFAULT \'58mm\', is_default INTEGER NOT NULL DEFAULT 0, last_used_at TEXT)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_activity_created ON activity_log(created_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_login_created ON login_attempts(created_at)',
    );
  }

  static Future<void> _createV1(Database db) async {
    await db.execute(
      'CREATE TABLE business_profile(id TEXT PRIMARY KEY, name TEXT NOT NULL, currency_code TEXT NOT NULL, currency_symbol TEXT NOT NULL, tax_percent INTEGER NOT NULL, tax_inclusive INTEGER NOT NULL, address TEXT, phone TEXT, updated_at TEXT NOT NULL, service_percent INTEGER NOT NULL DEFAULT 0, email TEXT, receipt_footer TEXT, logo_path TEXT)',
    );
    await db.execute(
      'CREATE TABLE menu_categories(id TEXT PRIMARY KEY, name TEXT NOT NULL, sort_order INTEGER NOT NULL, is_active INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE menu_items(id TEXT PRIMARY KEY, category_id TEXT, name TEXT NOT NULL, description TEXT, price_minor INTEGER NOT NULL, sku TEXT, is_active INTEGER NOT NULL, stock_tracking INTEGER NOT NULL, stock_quantity INTEGER NOT NULL, low_stock_threshold INTEGER NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, brand TEXT, barcode TEXT, unit TEXT DEFAULT \'pcs\', cost_minor INTEGER NOT NULL DEFAULT 0, wholesale_minor INTEGER NOT NULL DEFAULT 0, variant_name TEXT, photo_path TEXT)',
    );
    await db.execute(
      'CREATE TABLE customers(id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, notes TEXT, created_at TEXT NOT NULL, group_name TEXT, points INTEGER NOT NULL DEFAULT 0, credit_limit_minor INTEGER NOT NULL DEFAULT 0, debt_minor INTEGER NOT NULL DEFAULT 0)',
    );
    await db.execute(
      'CREATE TABLE floors(id TEXT PRIMARY KEY, name TEXT NOT NULL, sort_order INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE restaurant_tables(id TEXT PRIMARY KEY, floor_id TEXT, label TEXT NOT NULL, capacity INTEGER NOT NULL, is_active INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE orders(id TEXT PRIMARY KEY, display_number TEXT NOT NULL UNIQUE, order_type TEXT NOT NULL, customer_id TEXT, table_id TEXT, guest_count INTEGER NOT NULL, order_status TEXT NOT NULL, payment_status TEXT NOT NULL, notes TEXT, subtotal_minor INTEGER NOT NULL, tax_minor INTEGER NOT NULL, total_minor INTEGER NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, cancel_reason TEXT, service_minor INTEGER NOT NULL DEFAULT 0, discount_minor INTEGER NOT NULL DEFAULT 0, cashier_name TEXT, outlet_id TEXT, sync_status TEXT NOT NULL DEFAULT \'pending\', idempotency_key TEXT)',
    );
    await db.execute(
      'CREATE TABLE order_items(id TEXT PRIMARY KEY, order_id TEXT NOT NULL, menu_item_id TEXT, item_name TEXT NOT NULL, price_minor INTEGER NOT NULL, quantity INTEGER NOT NULL, line_discount_minor INTEGER NOT NULL, notes TEXT)',
    );
    await db.execute(
      'CREATE TABLE payments(id TEXT PRIMARY KEY, order_id TEXT NOT NULL, method TEXT NOT NULL, amount_minor INTEGER NOT NULL, status TEXT NOT NULL, reference TEXT, paid_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE stock_movements(id TEXT PRIMARY KEY, menu_item_id TEXT NOT NULL, delta INTEGER NOT NULL, reason TEXT NOT NULL, order_id TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE in_app_notifications(id TEXT PRIMARY KEY, type TEXT NOT NULL, title TEXT NOT NULL, message TEXT NOT NULL, related_id TEXT, read_at TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE app_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE backup_metadata(id TEXT PRIMARY KEY, provider TEXT NOT NULL, remote_path TEXT, created_at TEXT NOT NULL, size_bytes INTEGER NOT NULL, schema_version INTEGER NOT NULL, status TEXT NOT NULL)',
    );
    await db.execute('CREATE INDEX idx_orders_status ON orders(order_status)');
    await db.execute('CREATE INDEX idx_orders_created ON orders(created_at)');
    await db.execute('CREATE INDEX idx_items_order ON order_items(order_id)');
  }

  static Future<void> _createV2(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS outlets(id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT, phone TEXT, is_active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS staff_users(id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT, role TEXT NOT NULL, pin_hash TEXT, outlet_id TEXT, is_active INTEGER NOT NULL DEFAULT 1, last_login_at TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS suppliers(id TEXT PRIMARY KEY, name TEXT NOT NULL, contact_name TEXT, phone TEXT, email TEXT, address TEXT, notes TEXT, debt_minor INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS purchase_orders(id TEXT PRIMARY KEY, number TEXT NOT NULL UNIQUE, supplier_id TEXT, status TEXT NOT NULL, total_minor INTEGER NOT NULL DEFAULT 0, paid_minor INTEGER NOT NULL DEFAULT 0, notes TEXT, created_at TEXT NOT NULL, received_at TEXT)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS purchase_items(id TEXT PRIMARY KEY, purchase_order_id TEXT NOT NULL, menu_item_id TEXT, item_name TEXT NOT NULL, qty INTEGER NOT NULL, cost_minor INTEGER NOT NULL, received_qty INTEGER NOT NULL DEFAULT 0)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS shifts(id TEXT PRIMARY KEY, cashier_name TEXT NOT NULL, outlet_id TEXT, opened_at TEXT NOT NULL, closed_at TEXT, opening_cash_minor INTEGER NOT NULL DEFAULT 0, counted_cash_minor INTEGER, expected_cash_minor INTEGER, difference_minor INTEGER, status TEXT NOT NULL, notes TEXT)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS cash_movements(id TEXT PRIMARY KEY, shift_id TEXT, kind TEXT NOT NULL, amount_minor INTEGER NOT NULL, reason TEXT NOT NULL, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS returns(id TEXT PRIMARY KEY, order_id TEXT NOT NULL, reason TEXT NOT NULL, total_minor INTEGER NOT NULL, refund_method TEXT NOT NULL, approved_by TEXT, status TEXT NOT NULL, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS return_items(id TEXT PRIMARY KEY, return_id TEXT NOT NULL, menu_item_id TEXT, item_name TEXT NOT NULL, qty INTEGER NOT NULL, price_minor INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS promos(id TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL, kind TEXT NOT NULL, value INTEGER NOT NULL, min_purchase_minor INTEGER NOT NULL DEFAULT 0, category_id TEXT, starts_at TEXT, ends_at TEXT, usage_limit INTEGER, used_count INTEGER NOT NULL DEFAULT 0, is_active INTEGER NOT NULL DEFAULT 1)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS held_sales(id TEXT PRIMARY KEY, cart_json TEXT NOT NULL, customer_id TEXT, note TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS sync_queue(id TEXT PRIMARY KEY, idempotency_key TEXT NOT NULL UNIQUE, entity TEXT NOT NULL, entity_id TEXT NOT NULL, payload_json TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT \'pending\', created_at TEXT NOT NULL, last_error TEXT)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS price_history(id TEXT PRIMARY KEY, menu_item_id TEXT NOT NULL, old_price_minor INTEGER NOT NULL, new_price_minor INTEGER NOT NULL, changed_by TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS stock_counts(id TEXT PRIMARY KEY, menu_item_id TEXT NOT NULL, counted_qty INTEGER NOT NULL, system_qty INTEGER NOT NULL, variance INTEGER NOT NULL, note TEXT, created_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS subscriptions(id TEXT PRIMARY KEY, plan TEXT NOT NULL, status TEXT NOT NULL, started_at TEXT, expires_at TEXT, external_ref TEXT, updated_at TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_status ON sync_queue(status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_menu_barcode ON menu_items(barcode)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_menu_sku ON menu_items(sku)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shifts_status ON shifts(status)',
    );
  }

  static Future<void> closeForTest() async {
    await _db?.close();
    _db = null;
  }
}

String nowIso() => DateTime.now().toUtc().toIso8601String();
String newId() => uuidGen.v4();
