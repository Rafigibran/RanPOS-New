-- RanPOS Fase 1 sync schema. Run this file once in the Supabase
-- SQL Editor of the owner's own project. It is idempotent for tables
-- (IF NOT EXISTS) and policies are dropped and recreated by name.
-- Every table carries owner_id so Row Level Security can isolate
-- one business owner. Staff members sign in with the owner's
-- Supabase Auth account in Fase 1, per-staff RLS is a later phase
-- and is not claimed here. Money is integer minor units.

create extension if not exists "pgcrypto";

-- Outlets
create table if not exists public.outlets (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  address text,
  phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Categories
create table if not exists public.categories (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true
);

-- Products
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
  stock_quantity integer not null default 0,
  low_stock_threshold integer not null default 5,
  stock_tracking boolean not null default true,
  is_active boolean not null default true,
  photo_path text,
  idempotency_key text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_products_owner on public.products(owner_id);
create index if not exists idx_products_barcode on public.products(barcode);
create index if not exists idx_products_sku on public.products(sku);

-- Stock movements
create table if not exists public.stock_movements (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  menu_item_id text not null,
  delta integer not null,
  reason text not null,
  order_id text,
  created_at timestamptz not null default now()
);
create index if not exists idx_stock_movements_item on public.stock_movements(menu_item_id);

-- Customers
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

-- Suppliers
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

-- Purchase orders and items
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
  purchase_order_id text not null,
  menu_item_id text,
  item_name text not null,
  qty integer not null,
  cost_minor bigint not null,
  received_qty integer not null default 0
);

-- Sales, items and payments
create table if not exists public.sales (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  display_number text not null,
  order_type text not null,
  customer_id text,
  table_id text,
  outlet_id text,
  cashier_name text,
  order_status text not null default 'completed',
  payment_status text not null default 'unpaid',
  notes text,
  subtotal_minor bigint not null default 0,
  discount_minor bigint not null default 0,
  service_minor bigint not null default 0,
  tax_minor bigint not null default 0,
  total_minor bigint not null default 0,
  idempotency_key text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_sales_owner_created on public.sales(owner_id, created_at desc);
create table if not exists public.sale_items (
  id text primary key,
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
  order_id text not null,
  method text not null,
  amount_minor bigint not null,
  status text not null default 'confirmed',
  reference text,
  paid_at timestamptz not null default now()
);

-- Returns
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

-- Shifts and cash movements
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
  shift_id text,
  kind text not null,
  amount_minor bigint not null,
  reason text not null,
  created_at timestamptz not null default now()
);

-- Promos
create table if not exists public.promos (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  code text not null,
  name text not null,
  kind text not null,
  value bigint not null,
  min_purchase_minor bigint not null default 0,
  category_id text,
  usage_limit integer,
  used_count integer not null default 0,
  is_active boolean not null default true
);

-- Staff directory (PIN hashes stay local only, never synced)
create table if not exists public.staff_directory (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  name text not null,
  email text,
  role text not null,
  outlet_id text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Subscriptions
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

-- Row Level Security
alter table public.outlets enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.stock_movements enable row level security;
alter table public.customers enable row level security;
alter table public.suppliers enable row level security;
alter table public.purchase_orders enable row level security;
alter table public.sales enable row level security;
alter table public.returns enable row level security;
alter table public.shifts enable row level security;
alter table public.promos enable row level security;
alter table public.staff_directory enable row level security;
alter table public.subscriptions enable row level security;

-- One policy per table, owner only. Child tables without owner_id
-- (purchase_items, sale_items, sale_payments, cash_movements) do
-- not have RLS enabled in Fase 1. They are only reached through
-- their parent rows. Tightening them is a documented follow-up,
-- do not open them publicly.
do $$
declare
  t text;
begin
  for t in select unnest(array['outlets','categories','products','stock_movements','customers','suppliers','purchase_orders','sales','returns','shifts','promos','staff_directory','subscriptions']) loop
    execute format('drop policy if exists owner_all on public.%I', t);
    execute format('create policy owner_all on public.%I for all to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid())', t);
  end loop;
end $$;
