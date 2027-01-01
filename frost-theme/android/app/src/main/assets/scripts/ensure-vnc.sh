#!/bin/bash
# Xvnc + XFCE di :1 (127.0.0.1:5901). Jalan sebagai root semu proot, tanpa hak tambahan.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
export HOME=/root USER=root DISPLAY=:1
for c in Xvnc vncpasswd startxfce4; do
  command -v "$c" >/dev/null || { echo "PAKET_KURANG: $c"; exit 1; }
done
mkdir -p "$HOME/.vnc" /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix 2>/dev/null || true
PASSFILE="$HOME/.vnc/passwd"
if [ -z "${VNC_PASS:-}" ] && [ ! -s "$PASSFILE" ]; then
  VNC_PASS="$(head -c 256 /dev/urandom | tr -dc 'a-hj-km-np-zA-HJ-NP-Z2-9' | head -c 8)"
  echo "Password VNC acak: $VNC_PASS"
fi
if [ -n "${VNC_PASS:-}" ]; then
  (umask 077; echo "$VNC_PASS" | vncpasswd -f > "$PASSFILE")
fi
# netstat/ss tidak bisa membaca /proc/net di Android 10+, jadi coba sambung langsung.
if (exec 3<>/dev/tcp/127.0.0.1/5901) 2>/dev/null; then
  echo "VNC sudah berjalan"; exit 0
fi
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1
# Cek status aplikasi menyambung ke port ini berkala; jangan sampai dianggap serangan.
Xvnc :1 -geometry "${GEOMETRY:-720x1600}" -depth 24 -rfbport 5901 -localhost \
  -SecurityTypes VncAuth -rfbauth "$PASSFILE" -BlacklistThreshold=1000000 \
  >"$HOME/.vnc/xvnc.log" 2>&1 &
XPID=$!
sleep 2
kill -0 "$XPID" 2>/dev/null || { echo "ERROR: Xvnc berhenti"; tail -20 "$HOME/.vnc/xvnc.log"; exit 1; }
bash "$DIR/xstartup" >"$HOME/.vnc/session.log" 2>&1 &
echo "VNC 127.0.0.1:5901 berjalan"
