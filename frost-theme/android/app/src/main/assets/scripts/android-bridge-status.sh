#!/bin/bash
# android-bridge-status.sh — baca status Wi-Fi/BT/kernel yang ditulis NetworkBridge
# Usage di dalam guest: bash /root/android-bridge-status.sh
# File ditulis APK ke /run/android-* dan /home/user/.android-bridge/

echo "=== Nordix Android Bridge ==="
echo

for f in /run/android-wifi /run/android-bluetooth /run/android-kernel /run/android-network; do
  if [ -f "$f" ]; then
    echo "----- $f -----"
    cat "$f"
    echo
  else
    echo "(missing $f — buka System Admin → Sync bridge)"
  fi
done

# Fallback user path
if [ ! -f /run/android-wifi ] && [ -f /home/user/.android-bridge/android-wifi ]; then
  echo "----- /home/user/.android-bridge/ -----"
  cat /home/user/.android-bridge/*
fi

echo "=== uname (Android kernel via /proc bind) ==="
uname -a 2>/dev/null || true
