# Pembayaran paket lewat payment gateway

RanPOS memakai payment gateway untuk pembayaran paket STARTER dan
BUSINESS. Kunci gateway hanya ada di server sebagai Edge Function
Secrets, tidak pernah ada di kode aplikasi, di repo, atau di chat.
Aplikasi tidak pernah bicara langsung ke gateway.

## 1. Akun merchant dan verifikasi

1. Buat akun merchant di dasbor SekaliPay dan lengkapi verifikasi
   merchant (KYC) sampai status akun aktif.
2. Aktifkan metode QRIS di akun. Tanpa metode yang aktif, pembuatan
   tagihan gagal dengan pesan metode belum aktif.
3. Daftarkan domain website `ranpos.biz.id` di Pengaturan API.

## 2. Mode akses: Enhanced HMAC

Edge Function tidak punya IP publik tetap, jadi mode IP Whitelist
tidak bisa dipakai.

1. Buka Pengaturan API, Mode dan akses.
2. Matikan IP whitelist. Mode berubah menjadi Enhanced HMAC.
3. Bila IP whitelist tetap aktif tanpa IP terdaftar, semua
   permintaan ditolak dan aplikasi menampilkan pesan layanan belum
   disiapkan.

## 3. Kunci ke Edge Function Secrets

Di dasbor SekaliPay, buka Pengaturan API, API Keys. Kunci tampil
setelah verifikasi PIN. Salin API key dan secret key, lalu
masukkan sebagai Supabase Edge Function Secrets, di dasbor
Supabase, Edge Functions, Secrets. Jangan pernah mengirim kunci
ini lewat chat, email, atau menyimpannya di repo.

Nama secret yang dibaca fungsi `sekalipay-payment`:

- `SEKALIPAY_API_KEY`: API key dari dasbor.
- `SEKALIPAY_SECRET_KEY`: secret key dari dasbor.

`SUPABASE_SERVICE_ROLE_KEY` tidak perlu diisi manual. Kunci itu
sudah tersedia otomatis di semua Edge Function dengan nama yang
sama, dan dasbor menolak nama secret yang berawalan `SUPABASE_`.

Opsional:

- `SEKALIPAY_RETURN_URL`: alamat kembali setelah membayar.
  Bawaan: `https://ranpos.biz.id/payment-return.html`.

Bila salah satu kunci belum diisi, fungsi menjawab 501 dan
aplikasi mencatat paket sebagai tertunda, supaya pemilik tetap
bisa mengaktifkan paket dengan PIN setelah menerima pembayaran di
luar aplikasi.

## 4. Deploy fungsi

Supabase CLI tidak jalan di Termux, jadi deploy lewat tempelan
satu file di dasbor.

1. Di dasbor Supabase, buka Edge Functions, buat fungsi baru
   bernama `sekalipay-payment`.
2. Tempel seluruh isi
   `supabase/functions/sekalipay-payment/index-single-file.ts`
   ke editor, lalu Deploy.
3. Fungsi lama `dana-qris-create`,
   `sakurupiah-create-subscription`, dan `sakurupiah-webhook`
   tidak dipakai lagi. Hapus ketiganya dari dasbor bila sudah
   pernah dibuat, supaya tidak ada jalur pembayaran lama yang
   aktif.

## 5. Webhook dan Return URL

1. Di dasbor SekaliPay, Pengaturan API, Webhook dan Return URL:
   isi Callback URL default dengan
   `https://<ref-proyek>.supabase.co/functions/v1/sekalipay-payment/webhook`,
   ganti `<ref-proyek>` dengan ref proyek Supabase. Setiap
   tagihan juga membawa callback URL ini, jadi pengisian di
   dasbor adalah cadangan.
2. Isi Return URL default dengan
   `https://ranpos.biz.id/payment-return.html`.
3. Unggah `docs/payment-return.html` ke hosting domain
   `ranpos.biz.id` dengan nama file yang sama.

Webhook mengaktifkan paket secara otomatis begitu pembayaran
terkonfirmasi. Bila webhook belum sampai, tombol Periksa status
pembayaran di halaman Paket dan Langganan mengecek status
langsung dan mengaktifkan paket yang sudah lunas.

## 6. Uji coba

1. Di dasbor SekaliPay, ubah mode akun ke sandbox.
2. Dari aplikasi, pilih paket dan buat tagihan. Pindai kode QR
   atau buka halaman bayar, lalu pakai simulasi pembayaran di
   dasbor.
3. Paket harus berubah menjadi aktif. Periksa juga tombol
   Periksa status pembayaran.
4. Bila gagal, baca pesan di aplikasi: pesan sudah spesifik,
   misalnya verifikasi belum lengkap atau metode belum aktif.
   Perbaiki di dasbor, bukan di kode.
5. Setelah lulus uji, ubah mode akun ke produksi dan ulangi
   satu pembayaran nyata dengan nominal paket.

## 7. Biaya

Bawaan: biaya ditanggung pembeli dan ditambahkan di atas harga
paket, jadi pembeli membayar total yang tampil di dialog dan
pemilik menerima tepat harga paket. Pengaturan ini bisa diubah
di dasbor per metode. Jangan menghitung biaya sendiri di kode,
karena biaya dihitung backend dan bisa sedikit berbeda.

## 8. Kunci bocor atau diganti

Bila secret key bocor, buat kunci baru di Pengaturan API, API
Keys. API key dan secret key diganti bersamaan dan kunci lama
langsung tidak berlaku. Setelah itu perbarui kedua Edge Function
Secrets dengan kunci yang baru. Kunci yang pernah terkirim lewat
chat sebaiknya diganti setelah selesai disiapkan.
