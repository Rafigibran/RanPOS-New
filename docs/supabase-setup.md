# Supabase setup for RanPOS (user's own project)

RanPOS stores all business data directly in the owner's
Supabase project. There is no form in the app for backend
details, no local database for business data, and no offline
mode. The connection is set only at build time, through
GitHub Secrets passed as `--dart-define` values. Without
those values the app shows one plain setup screen and saves
nothing. Without internet, writes fail with a plain message
and are not saved locally.

## 1. Create a project

Create a project at supabase.com. Note its Project URL and its
publishable key (Settings -> API).

NEVER enter a secret key or service_role key in the app, in
source code, or in any file bundled with the app. A service_role
key bypasses Row Level Security and belongs only on a server
you control.

## 2. Run the complete schema

In the SQL Editor, run the whole file
`supabase/migrations/202612040001_ranpos_phase1.sql`. It
creates every table the app uses, including round-two tables
(activity log, vouchers, recipes, supplier returns, Bluetooth
printer settings), adds missing columns when run again, gives
every business table an `owner_id`, and enables Row Level
Security on all tables, including child tables. The file is
safe to run again: tables and columns are created only when
missing, and policies are dropped and recreated by name.

## 3. Enable email and password Auth

In Authentication, make sure email and password sign-in is
enabled. The first owner account is created from the login
screen. Staff PIN sign-in reads the `staff_users` table in the
same project, after an email session exists.

## 4. Test Row Level Security with two accounts

RLS is not verified live until the owner tests it: sign in
with the first account, create one product, then sign in with
a second account and confirm the product is not visible.
One account must never read another account's rows.

## 5. Set GitHub Secrets

In the `Rafigibran/RanPOS-New` repository, Settings, Secrets
and variables, Actions, set `SUPABASE_URL` and
`SUPABASE_ANON_KEY`. The CI workflow passes them to the build
as `--dart-define` values. Secrets do not carry over from
another repository.

## What was removed

The old setup in this document described entering a Project
URL and key inside the app, a private storage bucket for
backups, and a JSON backup snapshot. All of that is gone in
v1.3.0: no backup bucket is needed, no backup form exists in
the app, and no JSON backup file is created. PDF, Excel and
CSV exports for sharing are still available from the report
screens; they are reports, not database storage.
