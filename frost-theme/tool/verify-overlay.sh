#!/system/bin/sh
# Verifikasi sintaks fabricated overlay di perangkat nyata (target: Realme UI 6.0 / Android 15).
# Jalankan sebagai shell (adb) atau lewat Shizuku:
#   adb push tool/verify-overlay.sh /data/local/tmp/ && adb shell sh /data/local/tmp/verify-overlay.sh
#   (tanpa komputer: rish -c 'sh /data/local/tmp/verify-overlay.sh')
# Opsi --keep: biarkan overlay uji (system_accent1_500 = magenta) aktif untuk cek visual.
# Rollback manual: cmd overlay disable --user current com.android.shell:frost_verify_accent1_500

NAME=frost_verify_accent1_500
OWNER=com.android.shell
RES=android:color/system_accent1_500
KEEP=0
[ "$1" = "--keep" ] && KEEP=1
PASS=0
FAIL=0

ok()   { echo "[OK]     $*"; PASS=$((PASS + 1)); }
bad()  { echo "[GAGAL]  $*"; FAIL=$((FAIL + 1)); }
info() { echo "         $*"; }

cleanup() {
  if [ "$KEEP" = "0" ]; then
    cmd overlay disable --user current "$OWNER:$NAME" >/dev/null 2>&1
  fi
}
trap cleanup EXIT

echo "== 1. Lingkungan"
info "uid: $(id)"
info "Android $(getprop ro.build.version.release), SDK $(getprop ro.build.version.sdk), model $(getprop ro.product.model)"
info "build: $(getprop ro.build.display.id)"
info "realmeui=$(getprop ro.build.version.realmeui) oplusrom=$(getprop ro.build.version.oplusrom)"

echo "== 2. cmd overlay help"
HELP=$(cmd overlay help 2>&1)
if echo "$HELP" | grep -q fabricate; then
  ok "subperintah fabricate dikenal"
  echo "$HELP" | grep -A4 fabricate | while IFS= read -r line; do info "$line"; done
else
  bad "help tidak menyebut fabricate; ROM tidak mendukung"
  echo "== Hasil: $PASS OK, $FAIL gagal"
  exit 1
fi

echo "== 3. fabricate"
OUT=$(cmd overlay fabricate --target android --name "$NAME" "$RES" 0x1c 0xffff00ff 2>&1)
RC=$?
if [ "$RC" = "0" ]; then ok "fabricate $NAME"; else bad "fabricate kode=$RC: $OUT"; fi

echo "== 4. enable"
OUT=$(cmd overlay enable --user current "$OWNER:$NAME" 2>&1)
RC=$?
if [ "$RC" = "0" ]; then ok "enable"; else bad "enable kode=$RC: $OUT"; fi

echo "== 5. list"
LIST=$(cmd overlay list --user current 2>&1)
LINE=$(echo "$LIST" | grep "$OWNER:$NAME")
if [ -z "$LINE" ]; then
  bad "overlay tidak muncul di list (format keluaran berbeda?)"
  info "cuplikan list:"
  echo "$LIST" | head -n 8 | while IFS= read -r line; do info "$line"; done
else
  case "$LINE" in
    *"[x]"*) ok "list: aktif -> $LINE" ;;
    *)       bad "list: terdaftar tapi belum aktif -> $LINE" ;;
  esac
fi

echo "== 6. lookup (nilai setelah overlay)"
OUT=$(cmd overlay lookup --user current android "$RES" 2>&1)
RC=$?
info "keluaran: $OUT"
if [ "$RC" != "0" ]; then
  bad "lookup kode=$RC"
elif echo "$OUT" | grep -qi "ff00ff"; then
  ok "lookup mengembalikan warna uji ff00ff"
else
  bad "lookup tidak mengembalikan ff00ff"
fi

echo "== 7. disable"
if [ "$KEEP" = "1" ]; then
  info "--keep: overlay dibiarkan aktif; buka Pengaturan/panel notifikasi dan cari warna aksen magenta"
else
  OUT=$(cmd overlay disable --user current "$OWNER:$NAME" 2>&1)
  RC=$?
  if [ "$RC" = "0" ]; then ok "disable"; else bad "disable kode=$RC: $OUT"; fi
  if cmd overlay list --user current 2>&1 | grep "$OWNER:$NAME" | grep -q "\[x\]"; then
    bad "overlay masih aktif setelah disable"
  else
    ok "overlay tidak lagi aktif"
  fi
fi

echo "== Hasil: $PASS OK, $FAIL gagal"
[ "$FAIL" = "0" ]
