# Firebase Auth untuk reset kata sandi dan verifikasi email

RanPOS memakai dua sistem auth yang berjalan bersamaan, sesuai perintah pemilik:

- **Supabase Auth** tetap yang utama: masuk aplikasi, sesi, PIN karyawan, dan semua aturan akses database (RLS) memeriksa sesi Supabase.
- **Firebase Auth** hanya untuk email reset kata sandi dan email verifikasi. Akun Firebase adalah cermin akun Supabase (email dan kata sandi yang sama). Hasil aksi email disalin kembali ke akun Supabase oleh Edge Function `firebase-auth-sync`, memakai service role key yang tidak pernah keluar dari server.

Bila Firebase belum disiapkan, aplikasi otomatis memakai email reset dan konfirmasi dari Supabase (halaman `docs/reset-password.html`). Tidak ada yang rusak sebelum penyiapan selesai. Sejak file `android/app/google-services.json` masuk ke repo, Firebase di APK aktif tanpa Secret; yang masih harus disiapkan pemilik adalah langkah 1 (proyek dan template email), langkah 3 (halaman aksi), dan langkah 4 (Edge Function).

## 1. Buat proyek Firebase

1. Buka Firebase console (console.firebase.google.com), buat proyek baru, misal `ranpos`. Google Analytics tidak diperlukan, boleh dimatikan.
2. Menu Build, Authentication, Sign-in method: aktifkan penyedia **Email/Password** (baris pertama, bukan tautan email).
3. Menu Authentication, Settings, Authorized domains: tambah `ranpos.biz.id`.
4. Menu Authentication, Templates: buka template **Password reset** dan **Email verification**, tekan ikon pensil, tekan **Customize action URL**, isi `https://ranpos.biz.id/firebase-action.html`. Pengaturan ini berlaku untuk semua template.
5. Menu Project Settings, General, Your apps: tambah aplikasi **Web** (`</>`), beri nama misal `ranpos-web`. Salin nilai config: `apiKey`, `appId`, `messagingSenderId`, `projectId`. Nilai-nilai ini adalah konfigurasi publik aplikasi, bukan rahasia server, tetapi tetap jangan ditempel di chat atau repo; mereka masuk lewat GitHub Secrets.

## 2. Isi GitHub Secrets dan ganti workflow

File `android/app/google-services.json` (proyek `ranpos-new`, package `com.rafdevplay.ranpos`) sudah ada di repo, dan plugin Google Services sudah dipasang, jadi **APK tidak butuh Secret Firebase**: konfigurasi Android dibaca dari file tersebut. Secret di bawah ini hanya diperlukan untuk build web, yang tidak membaca file tersebut.

Di repo `RanPOS-New`, Settings, Secrets and variables, Actions, tambah bila build web dipakai:

- `FIREBASE_API_KEY` = nilai `apiKey`
- `FIREBASE_APP_ID` = nilai `appId`
- `FIREBASE_MESSAGING_SENDER_ID` = nilai `messagingSenderId`
- `FIREBASE_PROJECT_ID` = nilai `projectId`

Lalu ganti file `.github/workflows/flutter-ci.yml` lewat web UI dengan salinan terbaru di `docs/workflows/flutter-ci.yml` (salinan itu sudah menambahkan keempat nilai di atas sebagai `--dart-define`). Bila Secrets kosong, build APK tetap memakai Firebase lewat file `google-services.json`; build web memakai jalur Supabase.

## 3. Unggah halaman aksi ke domain

1. Buka `docs/firebase-action.html`, isi 5 placeholder sendiri: `apiKey`, `authDomain` (`<projectId>.firebaseapp.com`), `projectId`, URL proyek Supabase, dan anon key dari dashboard Supabase (Project Settings, API). Jangan menaruh service role key di halaman ini.
2. Unggah file hasil isi ke `https://ranpos.biz.id/firebase-action.html`, di hosting yang sama dengan halaman reset sebelumnya.

## 4. Deploy Edge Function firebase-auth-sync

Supabase CLI tidak jalan di Termux (menolak platform Android), jadi deploy lewat dashboard:

1. Dashboard Supabase, Edge Functions, buat function bernama `firebase-auth-sync`.
2. Tempel seluruh isi `supabase/functions/firebase-auth-sync/index-single-file.ts` (versi satu file, logikanya sama dengan `index.ts` + `verify_firebase.ts`). Deploy.
3. Di halaman function yang sama, Secrets, isi sendiri:
   - `FIREBASE_PROJECT_ID` = project ID Firebase
   - `SUPABASE_URL` = URL proyek Supabase
   - `SUPABASE_SERVICE_ROLE_KEY` = service role key dari dashboard (Project Settings, API). Kunci ini berhak penuh atas akun; jangan pernah mengirimnya lewat chat, jangan menaruhnya di kode atau di halaman web.

## 5. Uji langsung

1. Push kode 1.4.0, tunggu CI hijau, pasang APK.
2. Reset: di layar masuk tekan Lupa kata sandi, isi email, buka email Firebase, buka tautan (halaman di domain sendiri), isi kata sandi baru, lalu masuk ke aplikasi dengan kata sandi baru. Bila halaman sudah menyelaraskan, masuk langsung berhasil. Bila sinkronisasi di halaman gagal, aplikasi mencoba menyelaraskan otomatis saat masuk pertama dengan kata sandi baru.
3. Verifikasi: buat akun pemilik baru, buka tautan verifikasi dari email Firebase, lalu masuk. Bila masuk masih tertahan email belum dikonfirmasi, tekan Masuk sekali lagi: aplikasi memeriksa Firebase dan menyalin konfirmasinya, lalu masuk.
4. Bila halaman aksi menampilkan peringatan placeholder, berarti placeholder di langkah 3 belum diisi.

## Catatan

- Email Firebase dikirim dari `noreply@<projectId>.firebaseapp.com`. Nama pengirim bisa diubah di console, di template email.
- Saat akun dibuat, pengguna bisa menerima dua email: verifikasi Firebase dan konfirmasi Supabase. Kedua tautan sama-sama bisa dipakai; tautan Firebase mendarat di domain sendiri, tautan Supabase mendarat di halaman reset Supabase.
- Ganti kata sandi di dalam aplikasi mengubah kata sandi Supabase dulu, lalu mencoba menyelaraskan Firebase. Bila penyelarasan itu gagal, reset lewat Firebase berikutnya memperbaikinya otomatis saat masuk.
- Reset lewat Firebase mengubah kata sandi Firebase. Kata sandi Supabase ikut berubah lewat Edge Function di halaman aksi, atau otomatis saat masuk pertama setelah reset.
