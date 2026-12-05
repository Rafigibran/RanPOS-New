# Panel Admin RanPOS

Panel web untuk pemilik usaha: melihat statistik, menyetujui atau
menolak pembayaran manual, mengedit pengguna, mengubah paket,
mengedit profil usaha, dan melihat riwayat aktivitas. Panel ini
berjalan lokal di perangkat pemilik, tidak perlu hosting.

## Cara menjalankan di localhost

1. Di Termux, pasang Python bila belum ada: `pkg install -y python`.
2. Buka folder panel ini, lalu jalankan: `sh run-local.sh`.
3. Buka Chrome dan ketik alamat `http://localhost:8080`.
4. Bila Chrome tidak bisa membuka `localhost`, coba
   `http://127.0.0.1:8080`.

Server hanya menyajikan berkas statis dari folder ini. Tutup
dengan Ctrl+C bila selesai.

## Penyiapan pertama kali

1. Jalankan migrasi pembayaran manual di SQL Editor proyek
   Supabase: isi file
   `supabase/migrations/202612050001_manual_payments.sql`,
   jalankan satu kali. File ini membuat tabel `manual_payments`
   dan bucket privat `payment-proofs` untuk bukti bayar.
2. Buka panel, isi URL proyek dan kunci anon dari dasbor
   Supabase, menu Pengaturan, API. Keduanya hanya tersimpan di
   browser perangkat ini (localStorage), tidak ditulis di berkas
   apa pun. Jangan isi kunci service role di panel ini.
3. Masuk dengan email dan kata sandi akun pemilik yang sama
   dengan yang dipakai aplikasi RanPOS. Hanya akun itu yang
   bisa membaca dan mengubah data, sesuai aturan akses
   per pemilik di database.

## Cara memakai

- Ringkasan: paket aktif, pembayaran yang menunggu, langganan
  yang disetujui bulan ini, pengguna, produk, transaksi, dan
  outlet.
- Pembayaran: periksa bukti foto dan nominalnya. Nominal yang
  berbeda dengan harga paket ditandai. Menyetujui akan
  mengaktifkan paket pembeli. Menolak akan menghapus kartu
  tertunda di aplikasi.
- Pengguna: ubah nama, peran, outlet, dan status aktif. Buka
  kunci akun akan menghapus hitungan gagal masuk. Pengguna baru
  dibuat dari aplikasi, kata sandi dan PIN tidak diubah di sini.
- Langganan: ubah paket aktif secara manual dan lihat riwayat
  langganan.
- Usaha: ubah nama, nomor HP, email, alamat, persen pajak, dan
  catatan kaki struk.
- Aktivitas: riwayat aktivitas dan percobaan masuk terakhir.

## Fungsi pembayaran lama tidak dipakai lagi

Fungsi `sekalipay-payment` di dasbor Supabase tidak dipakai
lagi oleh aplikasi. Hapus fungsi itu dari dasbor bila sudah
tidak dibutuhkan. Kunci API yang dulu dipakai fungsi itu juga
sebaiknya diputar di dasbor penyedia, karena nilainya pernah
lewat chat.
