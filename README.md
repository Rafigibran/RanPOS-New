# RanPOS

Point of sale, built with Flutter for Android. Version `2.7.0+30`:
fully offline, no plans, no ads, no server, no login. All business data is
stored in a local SQLite database on the phone, every feature is
open, and the design is modern iOS-style frosted glass, dark by
default. An automatic backup runs at most once every 24 hours
into the RanPOS folder on the phone.

Android application ID: `com.rafdevplay.ranpos`.

Design: soft gradient backdrop, translucent glass cards with a
bright rim, large rounded corners, translucent app bars and a
frosted bottom bar, in light and dark mode. No reference asset
was copied; the code is original.

## What works (v2.7.0)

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
- Launcher icon: the owner's RP monogram artwork, in every
  density, plus adaptive and round icons. The Flutter default
  icon is gone. The CI template-restore step only copies
  missing files, so it never overwrites these icons.
- App updates: on every launch the app quietly checks the
  latest GitHub release of Rafigibran/RanPOS-New. When the
  phone is online and a newer release carries an APK file, a
  dialog offers it. Download runs inside the app with a
  progress bar, and the Install button hands the finished APK
  to the Android installer, so the new version installs
  without ever opening a browser. Offline, current, or a
  release without an APK, nothing appears. A manual
  "Periksa pembaruan" button lives in Settings.
- First-run setup: on a fresh install the app asks for the
  business name and the owner name before the cashier opens.
  The business name is saved with the IDR and 10 percent tax
  defaults, the owner name becomes the owner staff row, and
  the greeting uses the new name right away. The business name
  can be changed later in Settings. Upgrades with a saved
  business name or staff rows skip the setup.
- Products: CRUD, photo, SKU and barcode, category, brand, cost,
  sale and wholesale prices, variants, units, bundle note,
  active and inactive, duplicate, CSV export, price history.
  The Barcode field has a camera scan button that fills the
  field with the scanned code. No product limit.
- Stock: automatic decrease on sale, manual add and subtract,
  adjustment, stock opname with variance, transfer between
  outlets, movement history, minimum stock warnings, inventory
  value report.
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
  reports for all outlets. Best sellers (top 10 by quantity
  sold) and busy hours (24 hour buckets by order creation
  hour) follow the selected period and ignore cancelled
  orders.
- Customer debts: a sale can be paid in full, in part, or
  fully on credit. At checkout the cashier adds payment parts
  (cash, QRIS, transfer, card) and, when a customer is
  picked, can record the remainder as a debt with a due date
  (14 days by default, changeable). Overpayment is rejected.
  A shortfall without a customer is rejected with a plain
  message. The Hutang Pelanggan screen lists debts per
  customer with remaining amounts, due dates and overdue
  state (computed, never stored), records installments, and
  marks the order paid when the debt is settled. Installments
  are also order payments, so finance reports count the money
  when it actually arrives. Receipts show each payment part
  and the remaining debt. Database schema version 2 adds the
  debts, debt_payments and reservations tables; phones with
  the version 1 database gain them on upgrade, and all three
  tables ride along in backup format version 2.
- Table reservations: each table can be booked with a name,
  party size, date, time, duration (120 minutes by default)
  and an optional note. A new booking that overlaps a booked
  reservation for the same table is rejected; bookings that
  only touch end to start are allowed. Tables with a booking
  today show a reserved marker. Booked reservations can be
  seated or cancelled with confirmation.
- Barcode labels: each product card has a print label action
  that sends the product name, price and barcode number to
  the saved Bluetooth thermal printer, plus a real Code 128
  barcode graphic built as ESC/POS bytes when the barcode is
  printable ASCII of 1 to 30 characters. Products without a
  barcode print the name and price only. Label printing has
  not been tested on a real printer.
- Customers: CRUD, history, total purchases, groups, debt and
  credit limit, loyalty points, points exchanged for vouchers
  that really reduce the sale total, debt payment with history.
- Tables and kitchen (F&B): floors and tables, move and merge
  tables, split bill, dine-in, takeaway and delivery, item
  notes and simple toppings, kitchen display with new,
  preparing, ready and done stages and shareable kitchen
  tickets, simple recipes that reduce ingredient stock when
  recipe data exists.
- Staff and access: no login at all, the app opens straight
  to the cashier. The operator is the owner staff row when one
  exists, otherwise a built-in owner. There is no staff
  management screen: with no way to set an Owner or Manager
  PIN, approvals for price changes, large discounts, voids
  and returns pass without a PIN and are recorded under the
  owner. Activity log readable by the Owner.
- Receipts: configurable business name, address, phone, email,
  receipt footer, logo file, receipt number prefix, date format
  and number format, tax, transaction number, cashier, discounts
  and payment methods, reprint, WhatsApp, email and PDF. Every
  filled-in business field appears on the receipt preview, the
  shared text, the PDF and the Bluetooth print; an empty field is
  left off instead of showing a placeholder. The logo prints on
  the preview and the PDF; the thermal printer is text-only, so
  it cannot print the logo. Bluetooth thermal printing uses a
  real Bluetooth service (paired printers, saved default printer,
  58mm and 80mm paper, live connection status); it has not been
  verified on a real printer, so it is never claimed as printed.
- Data storage, local only: every create, change, delete
  and read goes to the SQLite database in
  `lib/data/schema.dart` through `lib/data/sqlite_store.dart`.
  There is no server, no sync queue, and no form in the app
  for backend details. The app works with no internet at all.
  SharedPreferences is used only for display preferences
  (theme, language, last backup time), never for business data
  or credentials. PDF, Excel and CSV exports are written to
  the Export folder (`RanPOS/Export` on shared storage, the
  same all-files-access rule as backups, falling back to the
  app-specific folder) and the path is shown after each
  export; the receipt PDF is shared from there through the
  system share sheet, which copies the file into its own
  cache first, so sharing works from any folder.
- Backup: at most once every 24 hours (checked at startup and
  when the app returns to the foreground) the whole database
  is written as one JSON file into the RanPOS folder. The
  folder lives on shared storage (`/storage/emulated/0/RanPOS`)
  when the app holds all-files access (Android 11 and above;
  granted once by the owner in system Settings, offered from
  the backup section in Settings), so it opens from any file
  manager. Without that access the folder falls back to the
  app-specific location, which Android hides. Backups left in
  the old folder are copied over the first time the shared
  folder is used. Automatic backups are pruned to the newest
  7; manual backups from Settings are never pruned. Settings
  also has restore from a backup file, which replaces all
  data after one confirmation. The backup file holds every
  table, so a restore rebuilds the database exactly. Backup
  format version 2 (v2.1.0): v2.0.0 backup files are not
  restored, because the staff table no longer carries email,
  password, and login columns.
- Donation: Settings has a Saweria donation link
  (https://saweria.co/rafdev) that opens in the browser.
- Settings: business profile, currency, tax, service charge,
  date and number formats from the device and currency,
  transaction numbering, payment methods, notifications,
  language, light and dark mode, access settings, negative
  stock policy, price rounding, backup, donation.
- Languages: Indonesian, English, Japanese, Simplified
  Chinese, Spanish, Arabic (RTL). Device locale on first
  launch, manual choice in Settings. New screens use
  Indonesian labels with id and en keys in `l10n.dart`;
  other languages fall back to English.

## No plans, no ads, no server

There are no subscription plans and no ads in this app. Every
feature is open for every user, including Bluetooth printing,
multi-outlet stock transfer, combined reports, and unlimited
products, outlets, accounts, and transactions. There is no
payment flow, no admin panel, and no account on any server:
the Supabase and Firebase integrations and the web admin
panel were removed in v2.0.0.

## Deferred, honestly not included

- Customer display, dashboard widget, marketplace and
  accounting integrations, stock prediction.
- Bluetooth thermal printing on a real printer.
- On-device barcode scan and on-device visual check of the
  new glass design. These need the owner on a real phone.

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
- Data from the old server version (v1.x) does not move to
  this version automatically: the local database starts empty.
  Export what is needed from the old version before switching.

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
download. In this VM the Gradle daemon fails, so the APK is
built by GitHub Actions. See below.

## Build with GitHub Actions

The GitHub connector cannot write `.github/workflows/` files and
cannot push binary template assets. So:

1. Push this source to `Rafigibran/RanPOS-New` (main),
   without `.github/workflows/`.
2. In the GitHub web UI, create `.github/workflows/flutter-ci.yml`
   and paste the exact contents of `docs/workflows/flutter-ci.yml`.
   If the workflow already exists from an earlier round, replace
   its contents with the current copy: the build no longer needs
   any Secrets except the signing key.
3. Push or re-run the workflow. Download `ranpos-apk` from the
   run's Artifacts section.

The workflow regenerates missing template binary assets
(gradle-wrapper.jar, launcher icons, web icons) from the installed
Flutter template before building, so only missing files are copied.
The build needs no backend Secrets: the only Secrets are the
four `ANDROID_*` signing Secrets.

## Release signing and updates

APK updates install over an older build only when both were
signed with the same key. CI signs with the owner's fixed
release keystore when the four `ANDROID_*` Secrets are set; see
`docs/signing-setup.md` for the one-time Termux keystore setup.
Without those Secrets the build falls back to debug signing and
an update over a differently signed APK is rejected by Android.

The first APK built with the fixed release key must be installed
after uninstalling the old build once, because the old build was
debug-signed with a different key. After that one uninstall,
later CI updates install directly. Never create a second release
keystore: a new key restarts the same update problem. The
keystore and its passwords are never committed; `android/key.properties`,
`*.keystore`, and `*.jks` are git-ignored.
