#!/usr/bin/env bash
# Memasang libproot.so & libproot_loader.so (arm64) ke jniLibs dan memeriksanya.
#   bash tool/install-proot.sh /path/libproot.so /path/libproot_loader.so
# Binary proot TIDAK ikut repo. Ambil build proot aarch64 yang dikompilasi untuk Android
# (mis. dari paket Termux `proot`), lalu ganti namanya jadi dua berkas di atas.
set -euo pipefail
[ $# -eq 2 ] || { echo "pakai: $0 libproot.so libproot_loader.so"; exit 1; }
dest="$(dirname "$0")/../android/app/src/main/jniLibs/arm64-v8a"
mkdir -p "$dest"
for f in "$1:libproot.so" "$2:libproot_loader.so"; do
  src="${f%%:*}"; name="${f##*:}"
  [ -f "$src" ] || { echo "tidak ada: $src"; exit 1; }
  if command -v file >/dev/null && ! file "$src" | grep -qi "aarch64\|ARM aarch64"; then
    echo "PERINGATAN: $src tampaknya bukan ELF aarch64"; fi
  cp "$src" "$dest/$name"; chmod 755 "$dest/$name"; echo "ok  $dest/$name"
done
echo "Selesai. Build ulang: flutter run. Cek di S-Terminal: perintah  engine"
