# RanPOS

Offline-first point of sale, built with Flutter for Android.
Android application ID: `com.rafdevplay.ranpos`. Version
`1.2.0+3` (putaran kedua): login dan hak akses, dapur F&B,
cetak Bluetooth nyata, penghitung paket, voucher dan resep.

Design follows the new 4-screen reference: blue header, soft blue
background, white cards, blue primary buttons, 2-column product
grid, period filters, transaction report, finance report (P&L),
and product management with total inventory value. Rebuilt with
original code. No reference asset was copied.

## What works (v1.2.0)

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
- Cash and shifts: open shift with opening cash, close shift
  with counted cash versus system cash and difference, cash
  in and out with reasons, per shift and per cashier reports,
  locked shifts after closing.
- Returns: partial or full return of a transaction, reason,
  Owner or Manager approval, automatic stock return, history
  and value report.
- Discounts and promos: percent and nominal promos, minimum
  purchase, category scope, period, promo codes, BOGO,
  usage limits, usage history, voucher codes that reduce
  the sale total.
- Reports: daily, weekly, monthly, yearly and custom periods,
  per product, category, cashier and outlet, gross and net
  profit, payment methods, purchases, returns, stock,
  customers, debt, expenses from cash movements, CSV export,
  Excel export for transactions, PDF export for finance
  reports and receipts, combined dashboard and combined
  reports for BUSINESS only.
- Customers: CRUD, history, total purchases, groups, debt and
  credit limit, loyalty points, points exchanged for vouchers
  that really reduce the sale total, debt payment with history.
- Tables and kitchen (F&B): floors and tables, move and merge
  tables, split bill, dine-in, takeaway and delivery, item
  notes and simple toppings, kitchen display with new,
  preparing, ready and done stages and shareable kitchen
  tickets, simple recipes that reduce ingredient stock when
  recipe data exists.
- Staff and access: app login gate, first-owner setup, email
  and password sign-in (online service when configured, local
  database otherwise), staff PIN sign-in for offline use,
  Owner, Manager, Cashier and Stock Keeper roles, active and
  inactive accounts, PIN and password change, temporary lock
  after 5 failed attempts with remaining time shown, automatic
  app lock after idle, sign out and switch user, cost and
  finance visibility limits, Owner or Manager PIN approval
  for price changes, large discounts, voids and returns,
  activity log and login history readable by the Owner,
  account limits enforced per plan.
- Receipts: configurable business name, address, phone, tax,
  transaction number, cashier, discounts and payment methods,
  reprint, WhatsApp, email and PDF. Bluetooth thermal printing
  uses a real Bluetooth service (paired printers, saved
  default printer, 58mm and 80mm paper, live connection
  status) for STARTER and above; it has not been verified on
  a real printer, so it is never claimed as printed.
- Offline and sync: full offline operation on SQLite, local
  sync queue with idempotency keys, connection and sync
  status in the UI, manual and automatic sync when online,
  sync history, duplicate prevention on retry. Supabase is
  the sync target. When SUPABASE_URL and SUPABASE_ANON_KEY
  are not supplied at build time, the app runs fully offline
  and sync reports not configured. Round-2 tables (activity
  log, vouchers, recipes, supplier returns, Bluetooth
  printers) are stored locally only; the Supabase migration
  in this repo still covers the phase-1 schema.
- Security and backup: local JSON backup and restore,
  optional server backup snapshot, data export, local
  credential hashes (never plain text), owner setup on first
  launch.
- Settings: business profile, currency, tax, service charge,
  date and number formats from the device and currency,
  transaction numbering, payment methods, notifications,
  language, light and dark mode, access settings, negative
  stock policy, price rounding.
- Languages: Indonesian, English, Japanese, Simplified
  Chinese, Spanish, Arabic (RTL). Device locale on first
  launch, manual choice in Settings. New screens use
  Indonesian labels with id and en keys in `l10n.dart`;
  other languages fall back to English.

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

Plan limits are enforced in the data service and visible on
the Plans screen as usage counters (products, transactions
this month, accounts, outlets). When FREE reaches 50 products
or 100 sales in a month, the app refuses the action with a
clear upgrade message. Paid features show an honest upgrade
sheet instead of pretending to work. The upgrade flow runs
end to end inside the app: pick a plan, request a payment
link from the server function, open the link when one is
returned, record a pending subscription, and activate with
the Owner PIN after payment is confirmed outside the app.
No fake success is ever shown. Until the server function is
ready, the app shows a plain message and the owner-activation
steps. Upgrade calls the server function for the payment
provider. See `docs/sakurupiah-setup.md`. The function is a
stub until the official endpoint is verified by the owner,
and live payment is not verified.

## Deferred, honestly not included

- Customer display, dashboard widget, marketplace and
  accounting integrations, stock prediction.
- Bluetooth thermal printing on a real printer.
- Live payments and webhook verification.
- Live sync against a real project, on-device barcode scan,
  and on-device visual check. These need the owner steps in
  `docs/SETUP_OWNER.md`.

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

1. Push this source to `Rafigibran/RanPOS-New` (main),
   without `.github/workflows/`.
2. In the GitHub web UI, create `.github/workflows/flutter-ci.yml`
   and paste the exact contents of `docs/workflows/flutter-ci.yml`.
3. Push or re-run the workflow. Download `ranpos-apk` from the
   run's Artifacts section.

The workflow regenerates missing template binary assets
(gradle-wrapper.jar, launcher icons, web icons) from the installed
Flutter template before building, so only missing files are copied.
