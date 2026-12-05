# Domain ranpos.biz.id untuk RanPOS: reset kata sandi dan email pengirim

> Sejak 1.4.0, reset kata sandi dan verifikasi email dikirim lewat
> Firebase Auth (lihat `docs/firebase-auth-setup.md`), dan halaman
> aksi Firebase ada di `docs/firebase-action.html`. Langkah di
> bawah ini tetap berlaku sebagai jalur cadangan bila Firebase
> belum disiapkan: aplikasi memakai jalur Supabase ini otomatis
> selama Secret Firebase kosong.

Domain dipakai untuk dua hal yang berbeda. Keduanya opsional
untuk satu sama lain: reset kata sandi jalan tanpa email
pengirim khusus, dan email pengirim khusus jalan tanpa halaman
reset. Tidak ada yang perlu dibeli selain yang tertulis di
bagian 3, yang memang boleh dilewati.

## 1. Halaman reset kata sandi di domain sendiri (gratis)

Alurnya: pengguna menekan Lupa kata sandi di aplikasi, menerima
email berisi tautan, tautan itu membuka halaman reset di
ranpos.biz.id, pengguna mengisi kata sandi baru di sana, lalu
masuk lagi ke aplikasi dengan kata sandi baru. Aplikasi tidak
lagi memakai tautan bawaan Supabase.

Yang harus dilakukan ke domain:

1. Isi dua nilai di file `docs/reset-password.html`: URL proyek
   Supabase dan anon key. Salin sendiri dari dashboard
   Supabase, Project Settings, API. Jangan kirim nilainya ke
   chat, dan jangan meminta orang lain mengisinya.
2. Unggah file itu ke hosting yang melayani ranpos.biz.id,
   dengan alamat persis `https://ranpos.biz.id/reset-password.html`.
   Bila domain belum punya hosting, kabari asisten: halaman
   ini bisa ditaruh di hosting statis gratis, dan alamatnya
   tetap sama.
3. Di dashboard Supabase, buka Authentication, URL
   Configuration, dan tambahkan alamat persis di atas ke
   Redirect URLs. Tanpa langkah ini Supabase mengabaikan
   alamat tersebut dan tautan email tidak sampai ke halaman
   reset.

Tidak ada perubahan DNS untuk bagian ini. Tautan pemulihan
hanya berlaku sekali: tautan yang sudah dibuka atau sudah
kedaluwarsa menampilkan pesan untuk meminta tautan baru dari
aplikasi.

## 2. Email pemulihan terkirim dari alamat domain sendiri (gratis, butuh DNS)

Tanpa langkah ini, email pemulihan tetap terkirim, tetapi dari
alamat bawaan Supabase (`noreply@mail.app.supabase.io`) dan
dibatasi 2 email per jam. Agar email terkirim dari alamat
seperti `noreply@ranpos.biz.id` dan batasnya naik, pakai SMTP
khusus lewat penyedia email transaksional. Contoh di bawah
memakai Resend, yang punya paket gratis. Penyedia lain caranya
sama, hanya nama host dan nilainya yang berbeda.

1. Buat akun di Resend, buka Domains, Add Domain, masukkan
   `ranpos.biz.id`.
2. Resend menampilkan catatan DNS yang harus ditambahkan di
   tempat DNS domain diatur (registrar atau Cloudflare):
   SPF (TXT), DKIM (TXT), DMARC (TXT), dan satu MX untuk
   subdomain pengiriman. Salin nilainya persis seperti yang
   ditampilkan Resend, karena nilainya berbeda untuk setiap
   akun. Jangan menebak nilainya dari panduan mana pun. Bila
   DNS memakai Cloudflare, catatan email harus berstatus
   DNS only, bukan proxied.
3. Tunggu Resend menyatakan domain terverifikasi. Biasanya
   hitungan menit, paling lama 48 jam.
4. Di Resend, buat API key dengan akses Sending saja.
5. Di dashboard Supabase, buka Authentication, SMTP Settings,
   aktifkan Custom SMTP, dan isi:
   Host `smtp.resend.com`, Port `587`, Username `resend`,
   Password API key Resend, Sender email alamat di domain
   yang sudah diverifikasi, misalnya `noreply@ranpos.biz.id`,
   Sender name `RanPOS`.
6. Di dashboard Supabase, buka Authentication, Rate Limits,
   dan naikkan batas email per jam setelah SMTP khusus aktif.

API key Resend dan kata sandi SMTP hanya dimasukkan ke kolom
dashboard. Jangan menempelkannya ke chat, file, atau repo.

## 3. Tautan email memakai subdomain sendiri (berbayar, boleh dilewati)

Agar tautan di dalam email juga memakai domain sendiri,
misalnya `https://api.ranpos.biz.id/auth/v1/...`, Supabase
menyediakan Custom Domain sebagai add-on berbayar untuk proyek
di paket berbayar. Caranya: di dashboard, Project Settings,
Custom Domains, tambahkan subdomain, lalu buat CNAME di DNS
yang mengarah ke `<ref-proyek>.supabase.co` dan satu TXT
`_acme-challenge` untuk verifikasi, persis seperti yang
ditampilkan dashboard. Setelah aktif, Auth memakai domain itu,
dan alamat Supabase di aplikasi harus diganti ke domain baru
saat build berikutnya.

Ini tidak diperlukan untuk reset kata sandi. Lewati saja bila
tidak ada kebutuhan khusus: halaman reset di bagian 1 dan
pengirim email di bagian 2 sudah membuat pengalaman pengguna
memakai domain sendiri, tanpa biaya tambahan.
