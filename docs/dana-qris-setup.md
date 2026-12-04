# Menyiapkan QRIS dinamis RanPOS (DANA Bisnis, Jalur B)

Paket STARTER dan BUSINESS dibayar dengan kode QRIS dinamis yang
dibuat dari string QRIS statis milik owner. String statis itu
hanya disimpan sebagai Secret Edge Function, tidak pernah masuk
kode aplikasi, repo, atau chat. Aplikasi hanya menerima string
QRIS dinamis yang sudah jadi, lalu menampilkannya sebagai kode QR.

## Cara kerja

1. Pemilik menekan Pilih STARTER atau BUSINESS di halaman Paket
   dan Langganan.
2. Aplikasi memanggil Edge Function `dana-qris-create` dengan
   nama paket dan harganya (STARTER Rp49.000, BUSINESS Rp199.000).
3. Function membaca Secret `QRIS_STATIC`, mengubah string statis
   menjadi QRIS dinamis dengan nominal harga paket (tag 01
   menjadi "12", tag 54 berisi nominal, CRC dihitung ulang),
   lalu mengembalikan string QRIS, referensi, dan nominal.
4. Aplikasi menampilkan kode QR. Pemilik memindainya dengan
   dompet digital atau m-banking lain, karena kode itu milik
   merchant miliknya sendiri.
5. Setelah dibayar, pemilik memeriksa notifikasi atau saldo
   DANA Bisnis, lalu mengaktifkan paket dengan PIN pemilik di
   halaman yang sama. Paket lama tetap aktif sampai aktivasi.
   Tidak ada pengecekan pembayaran otomatis di jalur ini.

## 1. Ambil string QRIS statis

1. Buka aplikasi DANA, menu DANA Bisnis, lalu QRIS Saya.
2. Tampilkan kode QRIS usaha dan pindai dengan aplikasi
   pemindai QR apa pun (atau unduh gambar QRIS-nya dan pindai
   dari galeri).
3. Salin teks panjang hasil pindaian. Teks itu diawali
   `000201010211` dan berisi `ID.DANA.WWW` dan `ID.CO.QRIS.WWW`.
   Jangan mengirim teks ini ke chat atau menyimpannya di file
   yang dibagikan.

## 2. Simpan sebagai Secret Edge Function

Di dashboard Supabase proyek RanPOS, buka Edge Functions,
lalu Secrets, dan buat Secret:

| Secret | Isi |
| --- | --- |
| `QRIS_STATIC` | Seluruh teks hasil pindaian langkah 1, persis sama |

Bila Secret belum diisi, Function menjawab 501 dan aplikasi
kembali ke alur lama: paket dicatat tertunda dan diaktifkan
dengan PIN pemilik. Bila teks yang disimpan bukan string QRIS
yang valid, Function menjawab 400 dan aplikasi menampilkan
pesan untuk memeriksa Secret.

## 3. Deploy Function

Cara utama: dari dashboard Supabase, tanpa CLI.

1. Buka Edge Functions, Create a new function, nama
   `dana-qris-create`.
2. Hapus isi editor, lalu tempel seluruh isi file
   `supabase/functions/dana-qris-create/index-single-file.ts`
   (versi satu file dari Function yang sama, dibuat khusus
   agar cukup satu tempelan).
3. Tekan Deploy.

Function tidak butuh Secret lain selain `QRIS_STATIC`, yang
sudah diisi di langkah 2.

Jalur lain, bila ingin memakai CLI: Supabase CLI tidak jalan
di Termux, ia menolak platform Android dengan error
`Unsupported platform: android`, seperti yang terjadi pada
4 Des 2026. CLI hanya jalan di Linux, macOS, atau Windows,
misalnya di dalam proot-distro Ubuntu. Di Termux langsung,
pakai dashboard saja.

## 4. Uji

1. Push kode aplikasi dan pasang APK dari CI seperti biasa.
2. Buka Paket dan Langganan, tekan Pilih STARTER.
3. Kode QR muncul dengan nominal Rp49.000 dan referensi.
   Pindai dengan dompet atau m-banking lain dan bayar.
4. Periksa notifikasi DANA Bisnis: nominal dan jam harus cocok.
5. Di aplikasi, tekan Saya sudah bayar, lalu tekan Aktifkan
   paket (PIN pemilik) dan masukkan PIN. Paket berubah
   menjadi STARTER.

## Verifikasi kode QRIS

Logika pengubah string QRIS ada di `qris.ts` dan sudah
diverifikasi dengan Node terhadap payload resmi dari
dokumentasi DANA (dibangun ulang byte demi byte) dan nilai
referensi CRC. Ulangi verifikasi kapan saja dengan:

```bash
node verify_qris.mjs
```

di dalam folder `supabase/functions/dana-qris-create/`.
Script itu hanya menguji fungsi murni dan tidak menyentuh
Secret apa pun.

## Batasan yang harus diketahui

- Kode QRIS ini tidak kedaluwarsa sendiri. Satu kode untuk
  satu pembayaran: jangan pakai ulang kode yang sama untuk
  pembayaran lain, dan selalu cocokkan nominal dan jam di
  notifikasi sebelum mengaktifkan paket.
- Tidak ada webhook atau pengecekan status otomatis di jalur
  ini. Otomatisasi penuh butuh API resmi DANA (Jalur A),
  yang memerlukan pendaftaran partner dan persetujuan DANA.
- String statis yang bocor memungkinkan orang lain membuat
  QRIS dinamis atas nama merchant. Jaga Secret seperti kata
  sandi: jangan dibagikan dan jangan dimasukkan ke repo.
