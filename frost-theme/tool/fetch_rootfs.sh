#!/usr/bin/env bash
# Unduh Alpine minirootfs ke asset Android supaya ikut di dalam APK.
# Nama .bin dipakai agar build Android tidak mengekstrak/mengganti nama arsip .gz.
set -Eeuo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/android/app/src/main/assets"
OUT="$DIR/alpine-rootfs.bin"
URL="https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64/alpine-minirootfs-3.20.3-aarch64.tar.gz"
SHA="041fa34a81788242df9e78fa69b97ab45b8ec47ddbf88864755610414a7bf3de"

mkdir -p "$DIR"
if ! echo "$SHA  $OUT" | sha256sum -c --status 2>/dev/null; then
  curl -fL --retry 3 -o "$OUT.tmp" "$URL"
  echo "$SHA  $OUT.tmp" | sha256sum -c
  mv "$OUT.tmp" "$OUT"
fi
echo "Alpine siap di dalam asset APK."
