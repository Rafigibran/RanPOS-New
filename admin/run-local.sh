#!/bin/sh
# Jalankan panel admin RanPOS di localhost.
# Di Termux, bila python3 belum ada: pkg install -y python
cd "$(dirname "$0")" || exit 1
echo "Panel admin RanPOS: buka http://localhost:8080 di browser."
echo "Tekan Ctrl+C untuk berhenti."
python3 -m http.server 8080
