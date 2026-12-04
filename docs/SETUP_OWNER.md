# Checklist owner, RanPOS Fase 1

Aplikasi jalan penuh offline tanpa langkah ini. Ikuti langkah
berurutan hanya untuk fitur yang dibutuhkan.

## 1. Jalankan skema Supabase (sinkronisasi)

1. Buka project Supabase owner di supabase.com.
2. Buka SQL Editor, tempel isi
   `supabase/migrations/202612040001_ranpos_phase1.sql`, jalankan.
3. Aktifkan Auth email/password di project bila belum aktif.
4. Catat Project URL dan publishable/anon key. Jangan pernah
   memasukkan secret key atau service_role key ke aplikasi.

## 2. Isi GitHub Secrets (build CI)

Di repo `Rafigibran/RanPOS-Restaurant`, Settings, Secrets and
variables, Actions, buat:

- `SUPABASE_URL`, isi Project URL.
- `SUPABASE_ANON_KEY`, isi publishable/anon key.

Workflow meneruskannya sebagai `--dart-define`. Bila Secrets
kosong, build tetap berhasil dan aplikasi jalan offline.

## 3. Buat workflow lewat web UI (sekali saja)

File workflow tidak bisa ditulis langsung oleh konektor GitHub
(403). Buat file `.github/workflows/flutter-ci.yml` di web UI
GitHub dengan isi persis dari `docs/workflows/flutter-ci.yml`,
lalu push commit apapun atau jalankan workflow manual. Unduh
`ranpos-apk` dari Artifacts run yang hijau.

## 4. Deploy Edge Function SakuRupiah (langganan)

Fungsi di `supabase/functions/sakurupiah-create-subscription`
adalah stub yang jujur sampai endpoint resmi diverifikasi.
Langkah owner:

1. Baca dokumen resmi SakuRupiah, catat endpoint dan format
   request dan signature webhook yang benar.
2. Set Edge Function Secrets di Supabase:
   `SAKURUPIAH_API_ID`, `SAKURUPIAH_API_KEY`,
   `SAKURUPIAH_API_BASE` (endpoint resmi yang terverifikasi).
3. Isi bagian TODO di fungsi dengan panggilan resmi tersebut,
   deploy dengan `supabase functions deploy sakurupiah-create-subscription`.
4. Uji upgrade paket STARTER dari layar Paket dan Langganan.
   Sampai fungsi mengembalikan payment URL, aplikasi menampilkan
   pesan setup, bukan sukses palsu.
5. Webhook di `supabase/functions/sakurupiah-webhook` juga stub
   sampai skema HMAC resmi diverifikasi dan diimplementasikan.

## 5. Instal dan uji di HP

1. Instal APK dari Artifacts CI.
2. Uji: buat produk, jual di Kasir, bayar tunai dan split,
   tahan dan lanjutkan transaksi, tutup shift, retur, ekspor
   PDF dan Excel, scan barcode kamera.
3. Uji Supabase: masuk email/password, tekan Sinkronkan
   Sekarang, periksa baris muncul di tabel `sales`.
4. Printer Bluetooth dan SakuRupiah live hanya boleh diklaim
   setelah diuji di perangkat dan project yang sebenarnya.

## Yang ditunda, jujur

- Dapur F&B dan Kitchen Order Ticket, customer display, widget
  dashboard, integrasi marketplace dan akuntansi, prediksi stok.
  Meja dan dine-in yang sudah ada dipertahankan.
- Cetak Bluetooth thermal belum terverifikasi di perangkat.
- Tidak ada iklan di aplikasi ini.
