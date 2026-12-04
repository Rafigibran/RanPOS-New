# RanPOS

Offline-first point of sale, built with Flutter for Android.
Android application ID: `com.rafdevplay.ranpos`

Design follows the new 4-screen reference: blue header, soft blue
background, white cards, blue primary buttons, 2-column product
grid, period filters, transaction report, finance report (P&L),
and product management with total inventory value. Rebuilt with
original code. No reference asset was copied.

## Fase 1, what works

- Dashboard: daily, weekly and monthly revenue, transaction count,
  profit and turnover, sales chart data from real sales, best
  sellers, low stock, payment method summary, recent transactions,
  and links to transaction and finance reports.
- POS (Kasir): search by name, SKU or barcode, camera barcode
  scan, external scanner keyboard input, category filters, grid
  and list views, cart with quantity steppers, price edit with
  role permission, per product and per transaction discounts
  (percent or nominal), tax default 10 percent and configurable
  service charge, notes, hold and resume, cancel, cash with
  automatic change, QRIS, bank transfer, card and e-wallet as
  recorded payments, split payment, partial payment, receipt
  preview with PDF share, WhatsApp text and email, and history
  from the cashier screen.
- Products: CRUD, photo, SKU and barcode, category, brand, cost,
  sale and wholesale prices, variants, units, bundle note,
  active and inactive, duplicate, CSV export, price history.
- Stock: automatic decrease on sale, manual add and subtract,
  adjustment, stock opname with variance, transfer between
  outlets (BUSINESS only), movement history, minimum stock
  warnings, inventory value report.
- Purchases and suppliers: supplier CRUD, purchase orders,
  goods receipt that updates stock and cost, direct purchase
  recording, supplier debt and payment, supplier returns,
  report per supplier.
- Customers: CRUD, history, total purchases, groups, debt and
  credit limit, basic loyalty points.
- Cash and shifts: open shift with opening cash, close shift
  with counted cash versus system cash and difference, cash
  in and out with reasons, per shift and per cashier reports,
  locked shifts after closing.
- Returns: partial or full return of a transaction, reason,
  Owner or Manager approval, automatic stock return, history
  and value report.
- Discounts and promos: percent and nominal promos, minimum
  purchase, category scope, usage limits, usage history.
- Reports: daily, weekly, monthly, yearly and custom periods,
  per product, category, cashier and outlet, gross and net
  profit, payment methods, purchases, returns, stock,
  customers, debt, expenses from cash movements, CSV export,
  Excel export for transactions, PDF export for finance
  reports and receipts.
- Staff and access: Owner, Manager, Cashier and Stock Keeper
  roles, PIN sign-in, cost and finance visibility limits,
  approval rules for discount, return and void, activity log
  from in-app notifications.
- Receipts: configurable business name, address, phone, tax,
  transaction number, cashier, discounts and payment methods,
  reprint, WhatsApp, email and PDF. Bluetooth thermal printing
  is settings only in Fase 1 and has not been verified on a
  device, so it is never claimed as printed.
- Offline and sync: full offline operation on SQLite, local
  sync queue with idempotency keys, connection and sync
  status in the UI, manual and automatic sync when online,
  sync history, duplicate prevention on retry. Supabase is
  the sync target. When SUPABASE_URL and SUPABASE_ANON_KEY
  are not supplied at build time, the app runs fully offline
  and sync reports not configured.
- Security and backup: Supabase Auth email and password when
  configured, staff PIN sessions offline, automatic app lock
  is handled by the device, local JSON backup and restore,
  optional Supabase Storage backup snapshot, data export.
- Settings: business profile, currency, tax, service charge,
  date and number formats from the device and currency,
  transaction numbering, payment methods, notifications,
  language, light and dark mode, access settings, negative
  stock policy, price rounding.
- Languages: Indonesian, English, Japanese, Simplified
  Chinese, Spanish, Arabic (RTL). Device locale on first
  launch, manual choice in Settings. New Fase 1 screens use
  Indonesian labels; shared screens keep the 6 languages.

## Subscription plans, no ads

There are no ads in this app on any plan.

- FREE Rp0 per month: 1 outlet, 1 account, max 50 products,
  max 100 transactions per month, basic cashier and stock,
  basic reports, 7-day history in the original spec is
  replaced by the confirmed limits above.
- STARTER Rp49.000 per month: 1 outlet, max 2 accounts,
  max 1.000 products, unlimited transactions under fair use,
  full product and stock management, full history, sales
  reports, Bluetooth printing setting, offline and sync.
- BUSINESS Rp199.000 per month: max 3 outlets, max 15
  accounts, max 15.000 products, all Pro features, multi
  outlet dashboard, stock transfer, combined reports, per
  outlet pricing settings, staff across outlets, advanced
  analytics, priority support.

Plan limits are enforced in the data service. When FREE
reaches 50 products or 100 sales in a month, the app refuses
the action with a clear upgrade message. Upgrade calls the
Supabase Edge Function for SakuRupiah. See
`docs/sakurupiah-setup.md`. The function is a stub until the
official SakuRupiah endpoint is verified by the owner.

## Deferred, honestly not included

- F&B kitchen display and Kitchen Order Ticket, customer
  display, dashboard widget, marketplace and accounting
  integrations, stock prediction. Tables and dine-in from
  the earlier RanPOS version are kept.
- Bluetooth thermal printing on a real printer.
- SakuRupiah live payments and webhook verification.
- Supabase live sync against a real project, on-device
  barcode scan, and on-device visual check. These need the
  owner steps in `docs/SETUP_OWNER.md`.

## Money and data rules

- Money is stored as integers in the smallest unit, never float.
- Order items snapshot name and price, so later menu edits do not
  change old transactions.
- Order status and payment status are separate fields.
- Stock is reduced when a sale is confirmed and returned when
  an order is cancelled or returned, with a recorded movement
  each time.
- The app starts completely empty: no demo menu, floors, tables
  or orders are ever created.

## Run and test

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
```

Local Android builds need an Android SDK and a working Gradle
download. In this VM the Gradle wrapper download fails on SSL,
so the APK is built by GitHub Actions. See below.

## Supabase and sync setup

Follow `docs/SETUP_OWNER.md`. In short: run
`supabase/migrations/202612040001_ranpos_phase1.sql` in the
owner project SQL Editor, set GitHub Secrets `SUPABASE_URL`
and `SUPABASE_ANON_KEY`, and create the workflow through the
web UI. Never put a secret key, service-role key, or
SakuRupiah key in source code or in a file bundled with the
app. Build-time values come only from `--dart-define`.

## Build with GitHub Actions

The GitHub connector cannot write `.github/workflows/` files and
cannot push binary template assets. So:

1. Push this source to `Rafigibran/RanPOS-Restaurant` (main),
   without `.github/workflows/`.
2. In the GitHub web UI, create `.github/workflows/flutter-ci.yml`
   and paste the exact contents of `docs/workflows/flutter-ci.yml`.
3. Push or re-run the workflow. Download `ranpos-apk` from the
   run's Artifacts section.

The workflow regenerates missing template binary assets
(gradle-wrapper.jar, launcher icons, web icons) from the installed
Flutter template before building, so only missing files are copied.
# RanPOS-New
