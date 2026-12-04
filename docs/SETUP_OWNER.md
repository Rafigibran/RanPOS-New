# Checklist owner, RanPOS v1.2.0

Aplikasi jalan penuh offline tanpa langkah ini. Ikuti langkah
berurutan hanya untuk fitur yang dibutuhkan. Jangan pernah
memasukkan kunci atau kata sandi ke kode, file, atau chat
publik. Nilai kredensial hanya diisi lewat Secrets dan
pengaturan server oleh owner.

## 1. Akun pemilik pertama dan login

1. Buka aplikasi pertama kali. Layar masuk meminta pembuatan
   akun pemilik pertama: nama, email, kata sandi, dan PIN.
2. Akun karyawan ditambah dari layar Karyawan oleh Owner atau
   Manager, dengan peran, outlet, status aktif, PIN, dan
   kata sandi bila perlu.
3. Masuk memakai email dan kata sandi, atau PIN karyawan untuk
   mode offline. Setelah 5 kali gagal, akun terkunci 5 menit
   dan layar menampilkan sisa waktu.
4. Ganti PIN dan kata sandi dari layar Karyawan (akun sendiri)
   atau dari layar edit karyawan (Owner atau Manager).
5. Aplikasi mengunci otomatis setelah tidak dipakai (bawaan
   5 menit, bisa diubah di Pengaturan). Keluar dan ganti
   pengguna tersedia dari menu atas.
6. Riwayat masuk dan riwayat aktivitas penting bisa dibuka
   Owner dari layar Riwayat Aktivitas.

## 2. Jalankan skema sinkronisasi (opsional)

1. Buka project sinkronisasi owner.
2. Buka SQL Editor, tempel isi
   `supabase/migrations/202612040001_ranpos_phase1.sql`, jalankan.
3. Aktifkan Auth email/password di project bila belum aktif.
4. Catat Project URL dan publishable/anon key. Jangan pernah
   memasukkan secret key atau service_role key ke aplikasi.
5. Tabel baru putaran kedua (riwayat aktivitas, voucher,
   resep, retur supplier, printer Bluetooth) tersimpan lokal
   saja sampai skema server diperbarui. Sinkronisasi tabel
   fase 1 tidak berubah.

## 3. Isi GitHub Secrets (build CI)

Di repo `Rafigibran/RanPOS-New`, Settings, Secrets and
variables, Actions, buat:

- `SUPABASE_URL`, isi Project URL.
- `SUPABASE_ANON_KEY`, isi publishable/anon key.

Workflow meneruskannya sebagai `--dart-define`. Bila Secrets
kosong, build tetap berhasil dan aplikasi jalan offline.

## 4. Buat workflow lewat web UI (sekali saja)

File workflow tidak bisa ditulis langsung oleh konektor GitHub
(403). Buat file `.github/workflows/flutter-ci.yml` di web UI
GitHub dengan isi persis dari `docs/workflows/flutter-ci.yml`,
lalu push commit apapun atau jalankan workflow manual. Unduh
`ranpos-apk` dari Artifacts run yang hijau.

## 5. Langganan dan aktivasi paket

1. Buka layar Paket dan Langganan. Penghitung pemakaian
   (produk, transaksi bulan ini, akun, outlet) terlihat di
   layar yang sama dengan batas paket aktif.
2. Pilih paket, lalu ikuti alur di aplikasi: aplikasi meminta
   tautan bayar ke fungsi server dan membukanya bila ada.
3. Setelah pembayaran dikonfirmasi di luar aplikasi, Owner
   mengaktifkan paket dari kartu langganan tertunda dengan
   PIN Owner. Tanpa aktivasi ini paket lama tetap aktif.
   Aplikasi tidak pernah menampilkan sukses palsu.
4. Bila fungsi server belum siap, aplikasi menampilkan pesan
   sederhana dan langkah aktivasi manual di atas. Itu jalur
   yang berfungsi sampai pembayaran live terverifikasi.

## 6. Deploy fungsi server langganan (owner, bila siap)

Fungsi di `supabase/functions/sakurupiah-create-subscription`
adalah stub yang jujur sampai endpoint resmi diverifikasi.
Langkah owner:

1. Baca dokumen resmi penyedia pembayaran, catat endpoint
   dan format request dan signature webhook yang benar.
2. Set Edge Function Secrets di server:
   `SAKURUPIAH_API_ID`, `SAKURUPIAH_API_KEY`,
   `SAKURUPIAH_API_BASE` (endpoint resmi yang terverifikasi).
3. Isi bagian TODO di fungsi dengan panggilan resmi tersebut,
   deploy dengan `supabase functions deploy sakurupiah-create-subscription`.
4. Uji upgrade paket STARTER dari layar Paket dan Langganan.
   Sampai fungsi mengembalikan payment URL, aplikasi
   menampilkan pesan setup, bukan sukses palsu.
5. Webhook di `supabase/functions/sakurupiah-webhook` juga stub
   sampai skema HMAC resmi diverifikasi dan diimplementasikan.

## 7. Instal dan uji di HP

1. Instal APK dari Artifacts CI.
2. Uji login: buat akun pemilik pertama, tambah kasir, kunci
   setelah 5 kali gagal, kunci otomatis, ganti PIN.
3. Uji: buat produk, jual di Kasir, bayar tunai dan split,
   tahan dan lanjutkan transaksi, tutup shift, retur, ekspor
   PDF dan Excel, scan barcode kamera.
4. Uji dapur: buat meja, pindah dan gabung meja, pisah
   tagihan, ubah status pesanan di layar Dapur.
5. Uji printer Bluetooth: nyalakan printer, pasangkan di
   pengaturan HP, buka Pengaturan Printer di aplikasi,
   sambungkan, cetak struk. Paket FREE menampilkan lembar
   upgrade, bukan tombol cetak.
6. Uji sinkronisasi: masuk email/password, tekan Sinkronkan
   Sekarang, periksa baris muncul di tabel server.
7. Printer Bluetooth dan pembayaran live hanya boleh diklaim
   setelah diuji di perangkat dan project yang sebenarnya.

## Yang ditunda, jujur

- Customer display, widget dashboard, integrasi marketplace
  dan akuntansi, prediksi stok.
- Cetak Bluetooth thermal belum terverifikasi di perangkat.
- Pembayaran live belum terverifikasi.
- Tidak ada iklan di aplikasi ini.
