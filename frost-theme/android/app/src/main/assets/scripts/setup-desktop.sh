#!/bin/sh
# Memasang XFCE + TigerVNC ke rootfs Alpine. Aman dijalankan ulang.
sh "$(dirname "$0")/setup-terminal.sh" desktop || exit 1
for c in Xvnc vncpasswd startxfce4; do
  command -v "$c" >/dev/null || { echo "ERROR: $c tidak terpasang"; exit 1; }
done
echo "Desktop siap. Tekan Start Desktop."
