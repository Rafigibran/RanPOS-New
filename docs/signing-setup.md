# Penyiapan penandatanganan release RanPOS

## Mengapa update gagal terpasang

Android hanya mau memasang update bila APK baru ditandatangani
dengan kunci yang sama dengan APK yang sudah terpasang. Selama
ini build release memakai kunci debug, dan setiap run CI membuat
kunci debug baru, sehingga setiap APK CI memakai kunci berbeda.
Akibatnya APK baru ditolak saat update dan hanya bisa dipasang
setelah hapus instalasi.

Perbaikannya: satu keystore release tetap, dibuat sekali oleh
owner, disimpan sebagai Secret GitHub, dan dipakai setiap run
CI. Build lokal tanpa keystore tetap jalan dengan kunci debug
seperti dulu, tetapi APK yang dibagikan ke HP harus selalu dari
CI setelah langkah di bawah selesai.

## 1. Buat keystore sekali di Termux

Keystore dibuat sekali dan tidak pernah dibuat ulang. Membuat
keystore baru sama dengan mengulang masalah ini dari awal.

```bash
pkg install openjdk-17
bash tools/make-release-keystore.sh
```

Script meminta alias dan kata sandi secara interaktif tanpa
menampilkannya, dan tidak menyimpan kata sandi ke file apapun.
File keystore dibuat di `$HOME/ranpos-release.keystore`. Simpan
file itu dan kata sandinya di tempat aman dan pribadi. Jangan
pernah memasukkan file keystore atau kata sandi ke repo, chat
publik, atau file apapun. Bila file keystore hilang, APK update
tidak bisa lagi dipasang di atas instalasi lama.

## 2. Isi 4 Secret GitHub

Di repo `Rafigibran/RanPOS-New`, buka Settings, Secrets and
variables, Actions, lalu buat:

| Secret | Isi |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Keluaran perintah `base64 $HOME/ranpos-release.keystore`, disalin seluruhnya |
| `ANDROID_KEYSTORE_PASSWORD` | Kata sandi keystore yang diketik saat membuat keystore |
| `ANDROID_KEY_ALIAS` | Alias kunci yang diketik saat membuat keystore |
| `ANDROID_KEY_PASSWORD` | Kata sandi kunci yang diketik saat membuat keystore |

Workflow hanya membaca Secret ini lewat environment dan
menulisnya ke file build. Nilainya tidak pernah dicetak ke log.
Bila Secret kosong, langkah penandatanganan dilewati diam-diam
dan build tetap jalan dengan kunci debug seperti dulu.

Secret server lama (`SUPABASE_URL`, `SUPABASE_ANON_KEY`,
dan Secret Firebase) tidak lagi dipakai sejak v2.0.0 dan
boleh dihapus dari Settings repo. Hanya 4 Secret
`ANDROID_*` di atas yang dibaca workflow.

## 3. Push ulang dan pasang APK baru

1. Push commit apapun atau jalankan ulang workflow di tab
   Actions. Pastikan run hijau.
2. Unduh `ranpos-apk` dari Artifacts run itu.
3. Hapus instalasi RanPOS lama di HP satu kali. Langkah ini
   wajib satu kali saja, karena APK lama ditandatangani dengan
   kunci debug yang berbeda.
4. Pasang APK baru. Mulai dari APK ini, setiap update dari CI
   memakai kunci yang sama dan bisa langsung dipasang tanpa
   hapus instalasi.

## 4. Memeriksa kunci tetap dipakai

Bila update berikutnya masih ditolak, periksa dulu run CI
terakhir: langkah "Restore release signing key" harus jalan
(bukan dilewati), dan APK harus berasal dari run yang sama.
Jangan membuat keystore baru untuk memperbaiki penolakan itu,
karena kunci baru justru membuat semua instalasi lama harus
dihapus lagi. Periksa Secret dan jalankan ulang workflow.

## Catatan untuk build lokal

File `android/key.properties` dan semua file `*.keystore` dan
`*.jks` diabaikan git dan tidak boleh masuk repo atau zip.
Build lokal tanpa file itu tetap jalan dengan kunci debug.
