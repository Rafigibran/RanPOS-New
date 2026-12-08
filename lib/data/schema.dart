// Local SQLite schema. This is the same table set the old
// server migration defined, translated to SQLite: uuid becomes TEXT,
// timestamptz becomes TEXT holding ISO-8601 strings, bigint
// becomes INTEGER, booleans become INTEGER 0/1, and the
// auth.uid() defaults are gone because the store always writes
// owner_id itself. There are no foreign keys: the app has always
// written child rows explicitly and a failed write leaves the
// rows already written in place, reported instead of hidden.
// The plan and payment tables are gone with
// the plan system: every feature is open and there is no
// payment flow left to record.
const List<String> localSchemaStatements = [
  '''
CREATE TABLE IF NOT EXISTS business_profile (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL DEFAULT '',
  currency_code TEXT NOT NULL DEFAULT 'IDR',
  currency_symbol TEXT NOT NULL DEFAULT 'Rp',
  tax_percent INTEGER NOT NULL DEFAULT 10,
  tax_inclusive INTEGER NOT NULL DEFAULT 0,
  address TEXT DEFAULT '',
  phone TEXT DEFAULT '',
  service_percent INTEGER NOT NULL DEFAULT 0,
  email TEXT,
  receipt_footer TEXT,
  logo_path TEXT,
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS app_settings (
  key TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  value TEXT NOT NULL DEFAULT ''
)''',
  '''
CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1
)''',
  '''
CREATE TABLE IF NOT EXISTS products (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  category_id TEXT,
  outlet_id TEXT,
  name TEXT NOT NULL,
  description TEXT,
  sku TEXT,
  barcode TEXT,
  brand TEXT,
  unit TEXT NOT NULL DEFAULT 'pcs',
  variant_name TEXT,
  price_minor INTEGER NOT NULL DEFAULT 0,
  cost_minor INTEGER NOT NULL DEFAULT 0,
  wholesale_minor INTEGER NOT NULL DEFAULT 0,
  customer_price_minor INTEGER NOT NULL DEFAULT 0,
  qty_price_json TEXT,
  stock_quantity INTEGER NOT NULL DEFAULT 0,
  low_stock_threshold INTEGER NOT NULL DEFAULT 5,
  stock_tracking INTEGER NOT NULL DEFAULT 1,
  is_active INTEGER NOT NULL DEFAULT 1,
  photo_path TEXT,
  batch_no TEXT,
  lot_no TEXT,
  expiry_date TEXT,
  location TEXT,
  created_at TEXT,
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS stock_movements (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  menu_item_id TEXT NOT NULL,
  delta INTEGER NOT NULL,
  reason TEXT NOT NULL,
  order_id TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS customers (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  phone TEXT,
  email TEXT,
  address TEXT,
  notes TEXT,
  group_name TEXT,
  points INTEGER NOT NULL DEFAULT 0,
  credit_limit_minor INTEGER NOT NULL DEFAULT 0,
  debt_minor INTEGER NOT NULL DEFAULT 0,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS suppliers (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  contact_name TEXT,
  phone TEXT,
  email TEXT,
  address TEXT,
  notes TEXT,
  debt_minor INTEGER NOT NULL DEFAULT 0,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS purchase_orders (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  number TEXT NOT NULL,
  supplier_id TEXT,
  status TEXT NOT NULL DEFAULT 'draft',
  total_minor INTEGER NOT NULL DEFAULT 0,
  paid_minor INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  created_at TEXT,
  received_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS purchase_items (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  purchase_order_id TEXT NOT NULL,
  menu_item_id TEXT,
  item_name TEXT NOT NULL,
  qty INTEGER NOT NULL,
  cost_minor INTEGER NOT NULL,
  received_qty INTEGER NOT NULL DEFAULT 0
)''',
  '''
CREATE TABLE IF NOT EXISTS sales (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  display_number TEXT NOT NULL,
  order_type TEXT NOT NULL,
  customer_id TEXT,
  table_id TEXT,
  guest_count INTEGER NOT NULL DEFAULT 1,
  order_status TEXT NOT NULL DEFAULT 'completed',
  payment_status TEXT NOT NULL DEFAULT 'unpaid',
  notes TEXT,
  subtotal_minor INTEGER NOT NULL DEFAULT 0,
  discount_minor INTEGER NOT NULL DEFAULT 0,
  service_minor INTEGER NOT NULL DEFAULT 0,
  tax_minor INTEGER NOT NULL DEFAULT 0,
  total_minor INTEGER NOT NULL DEFAULT 0,
  cashier_name TEXT,
  outlet_id TEXT,
  cancel_reason TEXT,
  kitchen_status TEXT NOT NULL DEFAULT 'new',
  split_group TEXT,
  created_at TEXT,
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS sale_items (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  order_id TEXT NOT NULL,
  menu_item_id TEXT,
  item_name TEXT NOT NULL,
  price_minor INTEGER NOT NULL,
  quantity INTEGER NOT NULL,
  line_discount_minor INTEGER NOT NULL DEFAULT 0,
  notes TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS sale_payments (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  order_id TEXT NOT NULL,
  method TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'confirmed',
  reference TEXT,
  paid_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS returns (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  order_id TEXT NOT NULL,
  reason TEXT NOT NULL,
  total_minor INTEGER NOT NULL,
  refund_method TEXT NOT NULL,
  approved_by TEXT,
  status TEXT NOT NULL DEFAULT 'completed',
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS return_items (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  return_id TEXT NOT NULL,
  menu_item_id TEXT,
  item_name TEXT NOT NULL,
  qty INTEGER NOT NULL,
  price_minor INTEGER NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS shifts (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  cashier_name TEXT NOT NULL,
  outlet_id TEXT,
  opened_at TEXT,
  closed_at TEXT,
  opening_cash_minor INTEGER NOT NULL DEFAULT 0,
  counted_cash_minor INTEGER,
  expected_cash_minor INTEGER,
  difference_minor INTEGER,
  status TEXT NOT NULL DEFAULT 'open',
  notes TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS cash_movements (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  shift_id TEXT,
  kind TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  reason TEXT NOT NULL,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS promos (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  value INTEGER NOT NULL,
  min_purchase_minor INTEGER NOT NULL DEFAULT 0,
  category_id TEXT,
  starts_at TEXT,
  ends_at TEXT,
  usage_limit INTEGER,
  used_count INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1
)''',
  '''
CREATE TABLE IF NOT EXISTS staff_users (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  role TEXT NOT NULL,
  pin_hash TEXT,
  outlet_id TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  type TEXT NOT NULL,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  related_id TEXT,
  read_at TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS outlets (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  address TEXT,
  phone TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS floors (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0
)''',
  '''
CREATE TABLE IF NOT EXISTS tables (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  floor_id TEXT,
  label TEXT NOT NULL,
  capacity INTEGER NOT NULL DEFAULT 4,
  is_active INTEGER NOT NULL DEFAULT 1,
  merged_into_id TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS activity_log (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  actor_name TEXT NOT NULL,
  actor_role TEXT,
  action TEXT NOT NULL,
  detail TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS vouchers (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  value INTEGER NOT NULL,
  min_purchase_minor INTEGER NOT NULL DEFAULT 0,
  customer_id TEXT,
  usage_limit INTEGER,
  used_count INTEGER NOT NULL DEFAULT 0,
  expires_at TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS voucher_uses (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  voucher_id TEXT NOT NULL,
  customer_id TEXT,
  order_id TEXT,
  amount_minor INTEGER NOT NULL,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS recipes (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  menu_item_id TEXT NOT NULL,
  ingredient_id TEXT NOT NULL,
  qty_per_portion INTEGER NOT NULL,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS supplier_returns (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  supplier_id TEXT NOT NULL,
  purchase_order_id TEXT,
  reason TEXT NOT NULL,
  total_minor INTEGER NOT NULL DEFAULT 0,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS supplier_return_items (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  return_id TEXT NOT NULL,
  menu_item_id TEXT,
  item_name TEXT NOT NULL,
  qty INTEGER NOT NULL,
  cost_minor INTEGER NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS customer_payments (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  customer_id TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  method TEXT NOT NULL,
  note TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS outlet_prices (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  outlet_id TEXT NOT NULL,
  menu_item_id TEXT NOT NULL,
  price_minor INTEGER NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS bluetooth_printers (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  name TEXT NOT NULL,
  mac_address TEXT NOT NULL,
  paper_size TEXT NOT NULL DEFAULT '58mm',
  is_default INTEGER NOT NULL DEFAULT 0,
  last_used_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS held_sales (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  cart_json TEXT NOT NULL,
  customer_id TEXT,
  note TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS price_history (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  menu_item_id TEXT NOT NULL,
  old_price_minor INTEGER NOT NULL,
  new_price_minor INTEGER NOT NULL,
  changed_by TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS stock_counts (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  menu_item_id TEXT NOT NULL,
  counted_qty INTEGER NOT NULL,
  system_qty INTEGER NOT NULL,
  variance INTEGER NOT NULL,
  note TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS debts (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  customer_id TEXT NOT NULL,
  order_id TEXT NOT NULL,
  total_minor INTEGER NOT NULL DEFAULT 0,
  paid_minor INTEGER NOT NULL DEFAULT 0,
  due_date TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open',
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS debt_payments (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  debt_id TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  method TEXT NOT NULL,
  note TEXT,
  paid_at TEXT,
  created_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS reservations (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL DEFAULT 'local-owner',
  table_id TEXT NOT NULL,
  customer_name TEXT NOT NULL,
  phone TEXT,
  party_size INTEGER NOT NULL DEFAULT 2,
  reserved_at TEXT NOT NULL,
  duration_minutes INTEGER NOT NULL DEFAULT 120,
  status TEXT NOT NULL DEFAULT 'booked',
  note TEXT,
  created_at TEXT
)''',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_sales_owner_display ON sales(owner_id, display_number)',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_purchase_orders_owner_number ON purchase_orders(owner_id, number)',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_promos_owner_code ON promos(owner_id, code)',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_vouchers_owner_code ON vouchers(owner_id, code)',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_outlet_prices_owner ON outlet_prices(owner_id, outlet_id, menu_item_id)',
  'CREATE UNIQUE INDEX IF NOT EXISTS uq_printers_owner_mac ON bluetooth_printers(owner_id, mac_address)',
  'CREATE INDEX IF NOT EXISTS idx_products_owner ON products(owner_id)',
  'CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode)',
  'CREATE INDEX IF NOT EXISTS idx_products_sku ON products(sku)',
  'CREATE INDEX IF NOT EXISTS idx_sales_owner_created ON sales(owner_id, created_at DESC)',
  'CREATE INDEX IF NOT EXISTS idx_sale_items_order ON sale_items(order_id)',
  'CREATE INDEX IF NOT EXISTS idx_sale_payments_order ON sale_payments(order_id)',
  'CREATE INDEX IF NOT EXISTS idx_stock_movements_item ON stock_movements(menu_item_id)',
  'CREATE INDEX IF NOT EXISTS idx_purchase_items_po ON purchase_items(purchase_order_id)',
  'CREATE INDEX IF NOT EXISTS idx_cash_movements_shift ON cash_movements(shift_id)',
  'CREATE INDEX IF NOT EXISTS idx_activity_created ON activity_log(created_at)',
  'CREATE INDEX IF NOT EXISTS idx_debts_customer ON debts(customer_id)',
  'CREATE INDEX IF NOT EXISTS idx_debts_order ON debts(order_id)',
  'CREATE INDEX IF NOT EXISTS idx_debt_payments_debt ON debt_payments(debt_id)',
  'CREATE INDEX IF NOT EXISTS idx_reservations_table ON reservations(table_id)',
  'CREATE INDEX IF NOT EXISTS idx_reservations_time ON reservations(reserved_at)',
];

/// Every table the backup dump and restore cover, in creation
/// order. Restore writes them in this order inside one
/// transaction; there are no foreign keys, so the order only
/// keeps the dump readable.
const List<String> backupTables = [
  'business_profile',
  'app_settings',
  'categories',
  'products',
  'stock_movements',
  'customers',
  'suppliers',
  'purchase_orders',
  'purchase_items',
  'sales',
  'sale_items',
  'sale_payments',
  'returns',
  'return_items',
  'shifts',
  'cash_movements',
  'promos',
  'staff_users',
  'notifications',
  'outlets',
  'floors',
  'tables',
  'activity_log',
  'vouchers',
  'voucher_uses',
  'recipes',
  'supplier_returns',
  'supplier_return_items',
  'customer_payments',
  'outlet_prices',
  'bluetooth_printers',
  'held_sales',
  'price_history',
  'stock_counts',
  'debts',
  'debt_payments',
  'reservations',
];
