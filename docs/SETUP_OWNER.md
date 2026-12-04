# Checklist owner, RanPOS v1.3.2

Semua data tersimpan langsung di database milik owner. Tidak
ada lagi penyimpanan data usaha di HP, tidak ada antrean
sinkronisasi, tidak ada formulir detail backend di aplikasi,
dan tidak ada mode offline lokal. Tanpa internet, tulis data
gagal dengan pesan sederhana dan data tidak tersimpan di HP.
Ikuti langkah berurutan. Jangan pernah memasukkan kunci atau
kata sandi ke kode, file, atau chat publik. Nilai kredensial
hanya diisi lewat Secrets oleh owner.

## 1. Jalankan SQL lengkap

1. Buka project database owner.
2. Buka SQL Editor, tempel isi
   `supabase/migrations/202612040001_ranpos_phase1.sql`, jalankan.
   File ini mencakup semua tabel yang dipakai aplikasi,
   termasuk tabel putaran kedua (riwayat aktivitas, voucher,
   resep, retur supplier, pengaturan printer, dan lainnya).
   Setiap tabel usaha punya `owner_id` dan RLS aktif di semua
   tabel, termasuk tabel anak.
3. Aktifkan Auth email/password di project bila belum aktif.
   Periksa juga pengaturan konfirmasi email, karena perilaku
   konfirmasi ditentukan pengaturan project ini, bukan oleh
   kode aplikasi: di Dashboard, buka Authentication, Providers,
   Email, dan lihat "Confirm email". Bila aktif, akun baru
   harus menekan tautan di emailnya sebelum bisa masuk, dan
   aplikasi menampilkan pesan periksa kotak masuk beserta
   tombol kirim ulang email konfirmasi. Bila nonaktif, akun
   baru bisa langsung masuk setelah dibuat.
4. Uji dengan dua akun: masuk dengan akun pertama, buat satu
   produk, lalu masuk dengan akun kedua dan pastikan produk
   itu tidak terlihat. RLS belum terverifikasi live sampai
   uji ini dilakukan owner.
5. Catat Project URL dan publishable/anon key. Jangan pernah
   memasukkan secret key atau service_role key ke aplikasi.

## 2. Isi GitHub Secrets (build CI)

Di repo `Rafigibran/RanPOS-New`, Settings, Secrets and
variables, Actions, buat:

- `SUPABASE_URL`, isi Project URL.
- `SUPABASE_ANON_KEY`, isi publishable/anon key.

Workflow meneruskannya sebagai `--dart-define`. Bila Secrets
kosong, build tetap berhasil tetapi aplikasi hanya menampilkan
layar penyiapan tanpa kolom input dan tidak menyimpan apapun.
Secrets harus diisi di repo RanPOS-New, karena Secrets tidak
ikut pindah dari repo lama.

## 3. Buat workflow lewat web UI (sekali saja) dan siapkan kunci release

File workflow tidak bisa ditulis langsung oleh konektor GitHub
(403). Buat file `.github/workflows/flutter-ci.yml` di web UI
GitHub dengan isi persis dari `docs/workflows/flutter-ci.yml`,
lalu push commit apapun atau jalankan workflow manual. Bila
workflow sudah ada dari putaran sebelumnya, ganti isinya dengan
salinan terbaru, karena langkah penandatanganan release baru
ditambahkan di putaran ini. Unduh `ranpos-apk` dari Artifacts
run yang hijau.

Supaya update APK bisa dipasang di atas instalasi lama, CI harus
menandatangani setiap APK dengan satu kunci tetap. Ikuti
`docs/signing-setup.md` sekali saja: buat keystore release di
Termux dengan `tools/make-release-keystore.sh`, isi 4 Secret
`ANDROID_*` lewat web GitHub, lalu push ulang. APK pertama
dengan kunci baru wajib dipasang setelah hapus instalasi lama
satu kali, karena APK lama memakai kunci debug yang berbeda.
Setelah itu update bisa langsung dipasang. Jangan pernah membuat
keystore kedua.

## 4. Akun pemilik pertama dan login

1. Instal APK dari Artifacts CI, lalu buka aplikasi. Bila
   muncul layar penyiapan, Secrets belum terisi, ulangi
   langkah 2 dan jalankan ulang workflow.
2. Layar masuk meminta pembuatan akun pemilik pertama: nama,
   email, kata sandi, dan PIN. Akun ini dibuat lewat Auth dan
   baris karyawan di tabel database.
3. Akun karyawan ditambah dari layar Karyawan oleh Owner atau
   Manager, dengan peran, outlet, status aktif, PIN, dan
   kata sandi bila perlu.
4. Masuk memakai email dan kata sandi, atau PIN karyawan
   setelah sesi email ada. Setelah 5 kali gagal, akun terkunci
   5 menit dan layar menampilkan sisa waktu. Bila database
   tidak terjangkau, login menampilkan pesan sederhana dan
   tidak masuk dengan data lokal.
5. Ganti PIN dan kata sandi dari layar Karyawan (akun sendiri)
   atau dari layar edit karyawan (Owner atau Manager).
6. Aplikasi mengunci otomatis setelah tidak dipakai (bawaan
   5 menit, bisa diubah di Pengaturan). Keluar dan ganti
   pengguna tersedia dari menu atas.
7. Riwayat masuk dan riwayat aktivitas penting bisa dibuka
   Owner dari layar Riwayat Aktivitas.

### Akun sudah ada: masuk dan pulihkan

Bila email sudah terdaftar di Auth tetapi aplikasi menampilkan
layar buat akun pemilik (ini terjadi bila pembuatan sebelumnya
berhenti di tengah jalan, atau bila aplikasi dibuka tanpa sesi
dan tabel karyawan belum bisa dibaca), jangan buat email baru:

1. Di layar buat akun pemilik, tekan "Sudah punya akun?
   Masuk". Email yang sudah diketik ikut terbawa ke form masuk.
2. Masuk dengan email dan kata sandi yang sama. Bila baris
   karyawan untuk email itu ada, kamu langsung masuk. Bila
   barisnya hilang, aplikasi memakai akun lama itu dan membuat
   ulang baris pemiliknya dari nama dan PIN yang diisi di form
   buat akun, lalu menampilkan pesan akun lama dipakai lagi.
   Untuk pulih dengan cara ini, isi form buat akun dengan
   email dan kata sandi yang sama, lalu tekan "Buat akun dan
   mulai": aplikasi akan masuk dengan akun lama, bukan
   membuat akun kedua.
3. Bila kata sandi salah, aplikasi menampilkannya dengan jelas
   dan tidak menyuruh coba email lain. Pakai "Lupa kata sandi"
   atau masukkan kata sandi yang benar.
4. Bila email belum dikonfirmasi, buka email konfirmasi dari
   kotak masuk, lalu tekan "Saya sudah konfirmasi, lanjutkan"
   di aplikasi. Tombol "Kirim ulang email konfirmasi" tersedia
   di layar yang sama bila email konfirmasi tidak sampai.
5. Bila sesi masih aktif saat aplikasi dibuka, layar buat akun
   tidak ditampilkan: aplikasi langsung ke form masuk atau
   PIN. Form masuk selalu bisa dicapai dari layar buat akun
   dan setelah keluar.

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

1. Instal APK dari Artifacts CI. Untuk APK pertama dengan kunci
   release tetap, hapus instalasi lama satu kali dulu, lalu
   pasang APK baru (lihat langkah 3).
2. Uji login: buat akun pemilik pertama, tambah kasir, kunci
   setelah 5 kali gagal, kunci otomatis, ganti PIN.
3. Uji tulis langsung: buat produk, jual di Kasir, bayar tunai
   dan split, tahan dan lanjutkan transaksi, tutup shift,
   retur, ekspor PDF dan Excel, scan barcode kamera. Setelah
   itu buka tabel di dashboard database dan pastikan baris
   baru ada di sana.
4. Uji tanpa internet: matikan internet, coba simpan produk.
   Aplikasi harus menampilkan pesan sederhana dan produk
   tidak boleh muncul setelah internet kembali, karena data
   tidak disimpan lokal.
5. Uji dapur: buat meja, pindah dan gabung meja, pisah
   tagihan, ubah status pesanan di layar Dapur.
6. Uji printer Bluetooth: nyalakan printer, pasangkan di
   pengaturan HP, buka Pengaturan Printer di aplikasi,
   sambungkan, cetak struk. Paket FREE menampilkan lembar
   upgrade, bukan tombol cetak.
7. Printer Bluetooth dan pembayaran live hanya boleh diklaim
   setelah diuji di perangkat dan project yang sebenarnya.

## Yang ditunda, jujur

- Customer display, widget dashboard, integrasi marketplace
  dan akuntansi, prediksi stok.
- Cetak Bluetooth thermal belum terverifikasi di perangkat.
- Pembayaran live belum terverifikasi.
- RLS belum terverifikasi live sampai uji dua akun di
  langkah 1 dilakukan.
- Tidak ada iklan di aplikasi ini.
