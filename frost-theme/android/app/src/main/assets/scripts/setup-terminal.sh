#!/bin/sh
# nordix-setup: menyiapkan terminal Alpine (proot). Aman dijalankan ulang.
#   nordix-setup            paket dasar (otomatis di sesi pertama)
#   nordix-setup dev        + nodejs, npm, compiler C/C++
#   nordix-setup desktop    + XFCE dan VNC
# POSIX sh: saat pertama jalan bash belum ada.
VER=1
MARK=/etc/nordix-terminal-ready
LOCK=/tmp/nordix-setup.lock
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

say()  { printf '\033[1;36m[nordix]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[nordix]\033[0m %s\n' "$*" >&2; }

case "${1:-base}" in
  base|dev|desktop) MODE="${1:-base}" ;;
  *) echo "pakai: nordix-setup [dev|desktop]"; exit 2 ;;
esac

# Kunci berupa symlink (atomik) berisi PID, supaya dua tab tidak memasang bersamaan.
if ! ln -s "$$" "$LOCK" 2>/dev/null; then
  pid="$(readlink "$LOCK" 2>/dev/null)"
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    fail "Penyiapan sedang berjalan di tab lain."
    exit 3
  fi
  rm -f "$LOCK"
  ln -s "$$" "$LOCK" || exit 1
fi
trap 'rm -f "$LOCK"' EXIT
trap 'fail "Dibatalkan. Lanjutkan kapan saja dengan: nordix-setup"; exit 130' INT TERM HUP

[ -s /etc/resolv.conf ] || printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' >/etc/resolv.conf
grep -q localhost /etc/hosts 2>/dev/null || echo '127.0.0.1 localhost' >>/etc/hosts

# Android memberi proses beberapa GID tambahan; beri nama agar `id` tidak mengeluh.
for g in $(id -G 2>/dev/null); do
  grep -q "^[^:]*:[^:]*:$g:" /etc/group || echo "aid_$g:x:$g:" >>/etc/group
done

grep -q '/community' /etc/apk/repositories 2>/dev/null ||
  sed -n 's#/main$#/community#p' /etc/apk/repositories >>/etc/apk/repositories

say "Memperbarui daftar paket (perlu internet)..."
if ! apk update; then
  fail "Gagal menghubungi server paket. Cek internet, lalu jalankan: nordix-setup"
  exit 1
fi

# Wajib: tanpa ini terminal dianggap belum siap.
say "Memasang paket inti..."
if ! apk add bash coreutils ca-certificates curl; then
  fail "Paket inti gagal dipasang. Jalankan lagi: nordix-setup"
  exit 1
fi

# Satu per satu bila sekaligus gagal, agar satu paket bermasalah tidak menahan yang lain.
MISSING=""
add() {
  apk add "$@" && return 0
  for p in "$@"; do apk add "$p" || MISSING="$MISSING $p"; done
}

say "Memasang alat dasar..."
add bash-completion findutils grep sed tar gzip xz unzip zip file less nano vim \
    wget git openssh iproute2 iputils-ping procps-ng htop tmux python3 py3-pip

case "$MODE" in
  dev)
    say "Memasang alat pengembang..."
    add nodejs npm build-base python3-dev
    ;;
  desktop)
    say "Memasang desktop (besar, bisa lama)..."
    add tigervnc xkbcomp xkeyboard-config xfce4 xfce4-terminal dbus dbus-x11 font-dejavu adwaita-icon-theme
    command -v dbus-uuidgen >/dev/null 2>&1 && dbus-uuidgen --ensure=/etc/machine-id
    ;;
esac

if [ -n "$MISSING" ]; then
  fail "Paket yang gagal:$MISSING"
  fail "Coba lagi dengan: nordix-setup $MODE"
  exit 1
fi

echo "$VER" >"$MARK"
say "Terminal siap. Anda root di dalam Linux ini (root semu, bukan root Android)."
