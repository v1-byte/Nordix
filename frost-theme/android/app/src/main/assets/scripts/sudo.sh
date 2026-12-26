#!/bin/sh
# nordix-sudo-shim: di proot Anda sudah root (semu), jadi sudo cukup meneruskan perintah.
user=root
shell=0
while [ $# -gt 0 ]; do
  case "$1" in
    -u) user="$2"; shift 2 || break ;;
    -g|-p|-C) shift 2 || break ;;
    -i|-s) shell=1; shift ;;
    --) shift; break ;;
    -v|-k|-K) [ $# -eq 1 ] && exit 0; shift ;;
    -*) shift ;;
    *) break ;;
  esac
done
if [ $# -eq 0 ]; then
  [ "$shell" = 1 ] || { echo "pakai: sudo [-u user] perintah" >&2; exit 1; }
  set -- "$(command -v bash || echo /bin/sh)" -l
fi
[ "$user" = root ] && exec env "$@"
# Pengguna lain: kutip tiap argumen lalu serahkan ke su.
cmd="exec env"
for a in "$@"; do
  cmd="$cmd '$(printf '%s' "$a" | sed "s/'/'\\\\''/g")'"
done
exec su -s /bin/sh "$user" -c "$cmd"
