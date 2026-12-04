-- RanPOS, skema lengkap Supabase saja. Jalankan file ini satu kali
-- di SQL Editor pada proyek milik pemilik usaha. File ini aman
-- dijalankan ulang: tabel dibuat bila belum ada, kolom ditambah
-- bila belum ada, dan kebijakan dibuat ulang dengan nama yang sama.
-- Uang selalu bilangan bulat dalam satuan terkecil, tidak pernah desimal.
--
-- Setiap tabel usaha punya owner_id. Tabel anak (misalnya sale_items
-- dan purchase_items) juga punya owner_id yang diisi saat baris
-- ditulis, supaya pembacaan yang selalu memfilter owner_id dan
-- kebijakan RLS bekerja tanpa gabungan tabel. RLS aktif di semua
-- tabel. Kebijakan di bawah ini belum terverifikasi live: setelah
-- menjalankan SQL ini, pemilik harus menguji dengan dua akun dan
-- memastikan satu akun tidak bisa membaca data akun lain.
--
-- Asumsi penyiapan: satu akun pemilik per proyek. Akun karyawan
-- memakai sesi akun pemilik yang sama, lalu PIN karyawan membedakan
-- siapa yang sedang memakai aplikasi.

create extension if not exists "pgcrypto";

-- Profil usaha, satu baris dengan id 'main'.
create table if not exists public.business_profile (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null default '',
  currency_code text not null default 'IDR',
  currency_symbol text not null default 'Rp',
  tax_percent integer not null default 10,
  tax_inclusive boolean not null default false,
  address text default '',
  phone text default '',
  service_percent integer not null default 0,
  email text,
  receipt_footer text,
  logo_path text,
  updated_at timestamptz not null default now()
);

-- Pengaturan aplikasi berupa pasangan kunci dan nilai.
create table if not exists public.app_settings (
  key text primary key,
  owner_id uuid not null default auth.uid(),
  value text not null default ''
);

-- Kategori produk.
create table if not exists public.categories (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true
);

-- Produk. Kolom batch, lot, tanggal kedaluwarsa, lokasi, harga
-- pelanggan, dan harga bertingkat dipakai layar produk.
create table if not exists public.products (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  category_id text,
  outlet_id text,
  name text not null,
  description text,
  sku text,
  barcode text,
  brand text,
  unit text not null default 'pcs',
  variant_name text,
  price_minor bigint not null default 0,
  cost_minor bigint not null default 0,
  wholesale_minor bigint not null default 0,
  customer_price_minor bigint not null default 0,
  qty_price_json text,
  stock_quantity integer not null default 0,
  low_stock_threshold integer not null default 5,
  stock_tracking boolean not null default true,
  is_active boolean not null default true,
  photo_path text,
  batch_no text,
  lot_no text,
  expiry_date text,
  location text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Pergerakan stok, satu baris per penambahan atau pengurangan.
create table if not exists public.stock_movements (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  menu_item_id text not null,
  delta integer not null,
  reason text not null,
  order_id text,
  created_at timestamptz not null default now()
);

-- Pelanggan.
create table if not exists public.customers (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  phone text,
  email text,
  address text,
  notes text,
  group_name text,
  points integer not null default 0,
  credit_limit_minor bigint not null default 0,
  debt_minor bigint not null default 0,
  created_at timestamptz not null default now()
);

-- Supplier.
create table if not exists public.suppliers (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  contact_name text,
  phone text,
  email text,
  address text,
  notes text,
  debt_minor bigint not null default 0,
  created_at timestamptz not null default now()
);

-- Pesanan pembelian dan itemnya.
create table if not exists public.purchase_orders (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  number text not null,
  supplier_id text,
  status text not null default 'draft',
  total_minor bigint not null default 0,
  paid_minor bigint not null default 0,
  notes text,
  created_at timestamptz not null default now(),
  received_at timestamptz
);
create table if not exists public.purchase_items (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  purchase_order_id text not null,
  menu_item_id text,
  item_name text not null,
  qty integer not null,
  cost_minor bigint not null,
  received_qty integer not null default 0
);

-- Penjualan, item penjualan, dan pembayaran. kitchen_status
-- dipakai layar dapur, split_group dipakai pemisah pesanan.
create table if not exists public.sales (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  display_number text not null,
  order_type text not null,
  customer_id text,
  table_id text,
  guest_count integer not null default 1,
  order_status text not null default 'completed',
  payment_status text not null default 'unpaid',
  notes text,
  subtotal_minor bigint not null default 0,
  discount_minor bigint not null default 0,
  service_minor bigint not null default 0,
  tax_minor bigint not null default 0,
  total_minor bigint not null default 0,
  cashier_name text,
  outlet_id text,
  cancel_reason text,
  kitchen_status text not null default 'new',
  split_group text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.sale_items (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  order_id text not null,
  menu_item_id text,
  item_name text not null,
  price_minor bigint not null,
  quantity integer not null,
  line_discount_minor bigint not null default 0,
  notes text
);
create table if not exists public.sale_payments (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  order_id text not null,
  method text not null,
  amount_minor bigint not null,
  status text not null default 'confirmed',
  reference text,
  paid_at timestamptz not null default now()
);

-- Retur penjualan dan itemnya.
create table if not exists public.returns (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  order_id text not null,
  reason text not null,
  total_minor bigint not null,
  refund_method text not null,
  approved_by text,
  status text not null default 'completed',
  created_at timestamptz not null default now()
);
create table if not exists public.return_items (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  return_id text not null,
  menu_item_id text,
  item_name text not null,
  qty integer not null,
  price_minor integer not null
);

-- Shift kasir dan pergerakan kas.
create table if not exists public.shifts (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  cashier_name text not null,
  outlet_id text,
  opened_at timestamptz not null default now(),
  closed_at timestamptz,
  opening_cash_minor bigint not null default 0,
  counted_cash_minor bigint,
  expected_cash_minor bigint,
  difference_minor bigint,
  status text not null default 'open',
  notes text
);
create table if not exists public.cash_movements (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  shift_id text,
  kind text not null,
  amount_minor bigint not null,
  reason text not null,
  created_at timestamptz not null default now()
);

-- Promo dan diskon.
create table if not exists public.promos (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  code text not null,
  name text not null,
  kind text not null,
  value bigint not null,
  min_purchase_minor bigint not null default 0,
  category_id text,
  starts_at text,
  ends_at text,
  usage_limit integer,
  used_count integer not null default 0,
  is_active boolean not null default true
);

-- Karyawan. pin_hash dan password_hash hanya tersimpan dalam
-- bentuk hash, tidak pernah teks asli. failed_attempts dan
-- locked_until dipakai penguncian setelah 5 kali gagal.
create table if not exists public.staff_users (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  email text,
  role text not null,
  pin_hash text,
  password_hash text,
  outlet_id text,
  is_active boolean not null default true,
  last_login_at timestamptz,
  failed_attempts integer not null default 0,
  locked_until text,
  created_at timestamptz not null default now()
);

-- Langganan paket. external_ref hanya penanda internal, misalnya
-- aktivasi oleh pemilik, bukan data pembayaran.
create table if not exists public.subscriptions (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  plan text not null,
  status text not null,
  started_at timestamptz,
  expires_at timestamptz,
  external_ref text,
  updated_at timestamptz not null default now()
);

-- Notifikasi di dalam aplikasi.
create table if not exists public.notifications (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  type text not null,
  title text not null,
  message text not null,
  related_id text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- Outlet, lantai, dan meja.
create table if not exists public.outlets (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  address text,
  phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.floors (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  sort_order integer not null default 0
);
create table if not exists public.tables (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  floor_id text,
  label text not null,
  capacity integer not null default 4,
  is_active boolean not null default true,
  merged_into_id text
);

-- Riwayat aktivitas dan riwayat percobaan masuk.
create table if not exists public.activity_log (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  actor_name text not null,
  actor_role text,
  action text not null,
  detail text,
  created_at timestamptz not null default now()
);
create table if not exists public.login_attempts (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  staff_id text,
  identifier text not null,
  success boolean not null default false,
  created_at timestamptz not null default now()
);

-- Voucher dan pemakaiannya.
create table if not exists public.vouchers (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  code text not null,
  name text not null,
  kind text not null,
  value integer not null,
  min_purchase_minor integer not null default 0,
  customer_id text,
  usage_limit integer,
  used_count integer not null default 0,
  expires_at text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.voucher_uses (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  voucher_id text not null,
  customer_id text,
  order_id text,
  amount_minor integer not null,
  created_at timestamptz not null default now()
);

-- Resep: bahan per porsi untuk satu produk.
create table if not exists public.recipes (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  menu_item_id text not null,
  ingredient_id text not null,
  qty_per_portion integer not null,
  created_at timestamptz not null default now()
);

-- Retur ke supplier dan itemnya.
create table if not exists public.supplier_returns (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  supplier_id text not null,
  purchase_order_id text,
  reason text not null,
  total_minor integer not null default 0,
  created_at timestamptz not null default now()
);
create table if not exists public.supplier_return_items (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  return_id text not null,
  menu_item_id text,
  item_name text not null,
  qty integer not null,
  cost_minor integer not null
);

-- Pembayaran utang pelanggan.
create table if not exists public.customer_payments (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  customer_id text not null,
  amount_minor integer not null,
  method text not null,
  note text,
  created_at timestamptz not null default now()
);

-- Harga produk per outlet.
create table if not exists public.outlet_prices (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  outlet_id text not null,
  menu_item_id text not null,
  price_minor integer not null
);

-- Printer Bluetooth yang pernah disimpan.
create table if not exists public.bluetooth_printers (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  mac_address text not null,
  paper_size text not null default '58mm',
  is_default boolean not null default false,
  last_used_at text
);

-- Penjualan yang ditahan di kasir.
create table if not exists public.held_sales (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  cart_json text not null,
  customer_id text,
  note text,
  created_at timestamptz not null default now()
);

-- Riwayat perubahan harga dan hasil opname stok.
create table if not exists public.price_history (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  menu_item_id text not null,
  old_price_minor integer not null,
  new_price_minor integer not null,
  changed_by text,
  created_at timestamptz not null default now()
);
create table if not exists public.stock_counts (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  menu_item_id text not null,
  counted_qty integer not null,
  system_qty integer not null,
  variance integer not null,
  note text,
  created_at timestamptz not null default now()
);

-- Kolom tambahan untuk tabel yang mungkin sudah dibuat oleh skema
-- Fase 1. Pernyataan ini tidak mengubah kolom yang sudah ada.
alter table if exists public.business_profile
  add column if not exists service_percent integer not null default 0,
  add column if not exists email text,
  add column if not exists receipt_footer text,
  add column if not exists logo_path text;
alter table if exists public.products
  add column if not exists outlet_id text,
  add column if not exists description text,
  add column if not exists brand text,
  add column if not exists barcode text,
  add column if not exists unit text not null default 'pcs',
  add column if not exists cost_minor bigint not null default 0,
  add column if not exists wholesale_minor bigint not null default 0,
  add column if not exists customer_price_minor bigint not null default 0,
  add column if not exists qty_price_json text,
  add column if not exists variant_name text,
  add column if not exists photo_path text,
  add column if not exists batch_no text,
  add column if not exists lot_no text,
  add column if not exists expiry_date text,
  add column if not exists location text;
alter table if exists public.sales
  add column if not exists guest_count integer not null default 1,
  add column if not exists cancel_reason text,
  add column if not exists kitchen_status text not null default 'new',
  add column if not exists split_group text,
  add column if not exists service_minor bigint not null default 0,
  add column if not exists discount_minor bigint not null default 0,
  add column if not exists cashier_name text,
  add column if not exists outlet_id text;
alter table if exists public.promos
  add column if not exists starts_at text,
  add column if not exists ends_at text;
alter table if exists public.tables
  add column if not exists merged_into_id text;
-- owner_id untuk tabel anak yang dibuat skema Fase 1 tanpa kolom itu.
alter table if exists public.purchase_items
  add column if not exists owner_id uuid default auth.uid();
alter table if exists public.sale_items
  add column if not exists owner_id uuid default auth.uid();
alter table if exists public.sale_payments
  add column if not exists owner_id uuid default auth.uid();
alter table if exists public.cash_movements
  add column if not exists owner_id uuid default auth.uid();

-- Batas unik per pemilik, bukan global, supaya dua pemilik yang
-- berbeda tidak saling menghalangi nomor atau kode yang sama.
create unique index if not exists uq_sales_owner_display
  on public.sales(owner_id, display_number);
create unique index if not exists uq_purchase_orders_owner_number
  on public.purchase_orders(owner_id, number);
create unique index if not exists uq_promos_owner_code
  on public.promos(owner_id, code);
create unique index if not exists uq_vouchers_owner_code
  on public.vouchers(owner_id, code);
create unique index if not exists uq_outlet_prices_owner
  on public.outlet_prices(owner_id, outlet_id, menu_item_id);
create unique index if not exists uq_printers_owner_mac
  on public.bluetooth_printers(owner_id, mac_address);

-- Index baca yang sering dipakai.
create index if not exists idx_products_owner on public.products(owner_id);
create index if not exists idx_products_barcode on public.products(barcode);
create index if not exists idx_products_sku on public.products(sku);
create index if not exists idx_sales_owner_created
  on public.sales(owner_id, created_at desc);
create index if not exists idx_sale_items_order
  on public.sale_items(order_id);
create index if not exists idx_sale_payments_order
  on public.sale_payments(order_id);
create index if not exists idx_stock_movements_item
  on public.stock_movements(menu_item_id);
create index if not exists idx_purchase_items_po
  on public.purchase_items(purchase_order_id);
create index if not exists idx_cash_movements_shift
  on public.cash_movements(shift_id);
create index if not exists idx_activity_created
  on public.activity_log(created_at);
create index if not exists idx_login_created
  on public.login_attempts(created_at);
create index if not exists idx_staff_email on public.staff_users(email);

-- RLS aktif di semua tabel, dan satu kebijakan per tabel: hanya
-- baris milik akun yang masuk yang bisa dibaca, ditulis, diubah,
-- dan dihapus. Tabel lama staff_directory dari skema Fase 1, bila
-- masih ada, ikut diamankan di blok berikut dan tidak dipakai lagi
-- oleh aplikasi.
do $$
declare
  t text;
begin
  for t in select unnest(array[
    'business_profile','app_settings','categories','products',
    'stock_movements','customers','suppliers','purchase_orders',
    'purchase_items','sales','sale_items','sale_payments','returns',
    'return_items','shifts','cash_movements','promos','staff_users',
    'subscriptions','notifications','outlets','floors','tables',
    'activity_log','login_attempts','vouchers','voucher_uses',
    'recipes','supplier_returns','supplier_return_items',
    'customer_payments','outlet_prices','bluetooth_printers',
    'held_sales','price_history','stock_counts'
  ]) loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists owner_all on public.%I', t);
    execute format(
      'create policy owner_all on public.%I for all to authenticated ' ||
      'using (owner_id = auth.uid()) with check (owner_id = auth.uid())',
      t
    );
  end loop;
  if exists (
    select 1 from information_schema.tables
    where table_schema = 'public' and table_name = 'staff_directory'
  ) then
    execute 'alter table public.staff_directory enable row level security';
    execute 'drop policy if exists owner_all on public.staff_directory';
    execute 'create policy owner_all on public.staff_directory for all ' ||
      'to authenticated using (owner_id = auth.uid()) ' ||
      'with check (owner_id = auth.uid())';
  end if;
end $$;

-- Komentar singkat per tabel utama.
comment on table public.sales is 'Penjualan. Uang dalam satuan terkecil.';
comment on table public.staff_users is 'Karyawan. PIN dan kata sandi hanya hash.';
comment on table public.subscriptions is 'Langganan paket.';
comment on table public.activity_log is 'Riwayat aktivitas.';
