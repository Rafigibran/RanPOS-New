#!/usr/bin/env bash
# Membuat keystore release RanPOS di Termux. Jalankan sekali saja.
# Keystore ini adalah kunci tetap untuk semua APK RanPOS berikutnya.
# Jangan pernah membuat keystore baru untuk update, dan jangan
# pernah memasukkan file ini atau kata sandinya ke repo, chat
# publik, atau file apapun. Script ini tidak menyimpan kata sandi
# ke file manapun dan tidak menampilkannya di layar.
#
# Syarat: keytool dari paket openjdk-17.
#   pkg install openjdk-17
#
# Cara pakai:
#   bash tools/make-release-keystore.sh
#
# Setelah keystore jadi, ikuti instruksi yang dicetak script
# untuk mengisi 4 Secret GitHub, lalu push ulang agar CI memakai
# kunci tetap ini. Pembuatan keystore adalah langkah owner.

set -euo pipefail

if ! command -v keytool >/dev/null 2>&1; then
  echo "keytool tidak ditemukan. Pasang dulu: pkg install openjdk-17"
  exit 1
fi

KEYSTORE_FILE="$HOME/ranpos-release.keystore"

if [ -e "$KEYSTORE_FILE" ]; then
  echo "File $KEYSTORE_FILE sudah ada."
  echo "Jangan buat keystore baru: APK update harus memakai kunci yang sama."
  echo "Cadangkan file itu di tempat aman, lalu isi Secret dari file itu."
  exit 1
fi

read -rp "Alias kunci [ranpos]: " KEY_ALIAS
KEY_ALIAS="${KEY_ALIAS:-ranpos}"

read -rsp "Kata sandi keystore (tidak ditampilkan): " STORE_PASS
echo
read -rsp "Ulangi kata sandi keystore: " STORE_PASS_AGAIN
echo
if [ "$STORE_PASS" != "$STORE_PASS_AGAIN" ]; then
  echo "Kata sandi tidak sama. Ulangi dari awal."
  exit 1
fi
if [ -z "$STORE_PASS" ]; then
  echo "Kata sandi tidak boleh kosong."
  exit 1
fi

read -rsp "Kata sandi kunci, Enter bila sama dengan kata sandi keystore (tidak ditampilkan): " KEY_PASS
echo
KEY_PASS="${KEY_PASS:-$STORE_PASS}"

keytool -genkeypair -v \
  -keystore "$KEYSTORE_FILE" \
  -alias "$KEY_ALIAS" \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass "$STORE_PASS" -keypass "$KEY_PASS" \
  -dname "CN=RanPOS, OU=RafDev Play, O=RafDev Play, C=ID"

echo
echo "Keystore dibuat: $KEYSTORE_FILE"
echo "Simpan file itu dan kedua kata sandi di tempat aman dan pribadi."
echo "Kehilangan file ini berarti APK update tidak bisa lagi dipasang"
echo "di atas instalasi lama."
echo
echo "Langkah berikutnya, isi 4 Secret di repo Rafigibran/RanPOS-New,"
echo "Settings, Secrets and variables, Actions:"
echo
echo "1. ANDROID_KEYSTORE_BASE64"
echo "   Jalankan perintah ini, lalu salin seluruh keluarannya ke Secret:"
echo "   base64 $KEYSTORE_FILE"
echo
echo "2. ANDROID_KEYSTORE_PASSWORD"
echo "   Isi dengan kata sandi keystore yang baru saja kamu ketik."
echo
echo "3. ANDROID_KEY_ALIAS"
echo "   Isi dengan: $KEY_ALIAS"
echo
echo "4. ANDROID_KEY_PASSWORD"
echo "   Isi dengan kata sandi kunci yang baru saja kamu ketik."
echo
echo "Lalu push commit apapun atau jalankan ulang workflow agar CI"
echo "membangun APK dengan kunci tetap ini. APK pertama dengan kunci"
echo "baru harus dipasang setelah hapus instalasi lama satu kali,"
echo "karena kunci lamanya berbeda. Setelah itu update bisa langsung"
echo "dipasang tanpa hapus instalasi. Penjelasan lengkap ada di"
echo "docs/signing-setup.md."
