#!/usr/bin/env bash
# Bangun rootfs Debian 12 arm64 (debootstrap minbase). Jalankan di Debian/Ubuntu:
#   sudo apt install debootstrap debian-archive-keyring qemu-user-static binfmt-support
#   sudo bash tool/build-debian-rootfs.sh
# (qemu tidak perlu bila mesinnya sudah arm64.)
# Hasil tidak akan identik byte-per-byte dengan berkas lama karena paket Debian terus diperbarui.
set -Eeuo pipefail

[ "$(id -u)" = 0 ] || { echo "Jalankan dengan sudo." >&2; exit 1; }
DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$DIR/android/app/src/main/assets/debian-rootfs.bin"
KERJA="$(mktemp -d)"
trap 'rm -rf "$KERJA"' EXIT
chmod 755 "$KERJA"

if [ "$(dpkg --print-architecture)" = arm64 ]; then
  debootstrap --arch=arm64 --variant=minbase bookworm "$KERJA" http://deb.debian.org/debian
else
  QEMU_AARCH64="$(command -v qemu-aarch64-static)"
  debootstrap --foreign --arch=arm64 --variant=minbase bookworm "$KERJA" http://deb.debian.org/debian
  install -D "$QEMU_AARCH64" "$KERJA/usr/bin/qemu-aarch64-static"
  chroot "$KERJA" /debootstrap/debootstrap --second-stage
  rm -f "$KERJA/usr/bin/qemu-aarch64-static"
fi
chroot "$KERJA" apt-get clean
rm -rf "$KERJA"/var/lib/apt/lists/* "$KERJA"/var/log/bootstrap.log
echo 'nameserver 1.1.1.1' > "$KERJA/etc/resolv.conf"

# Tanpa hard link dan device node: keduanya gagal diekstrak di Android.
tar -C "$KERJA" --numeric-owner --hard-dereference --exclude='./dev/*' -cf - . | gzip -9n > "$OUT"

echo "Ditulis: $OUT"
echo "Perbarui SHA-256 'debian' di LinuxEnv.kt menjadi: $(sha256sum "$OUT" | cut -d' ' -f1)"
