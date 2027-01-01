#!/usr/bin/env bash
# Bootstrap Android untuk clone bersih. Hanya mengisi Gradle wrapper yang hilang;
# konfigurasi Android, Manifest, dan kode Kotlin proyek tidak ditimpa.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ANDROID_DIR="$PROJECT_DIR/android"
WRAPPER_DIR="$ANDROID_DIR/gradle/wrapper"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Error: Flutter SDK tidak ditemukan di PATH." >&2
  echo "Pasang Flutter terlebih dahulu, lalu verifikasi dengan: flutter doctor -v" >&2
  exit 1
fi

bash "$SCRIPT_DIR/fetch_rootfs.sh"

if [[ ! -f "$WRAPPER_DIR/gradle-wrapper.properties" ]]; then
  echo "Error: android/gradle/wrapper/gradle-wrapper.properties tidak ditemukan." >&2
  echo "File konfigurasi wrapper ini harus ada di repository." >&2
  exit 1
fi

if [[ -x "$ANDROID_DIR/gradlew" && -f "$WRAPPER_DIR/gradle-wrapper.jar" ]]; then
  echo "Gradle wrapper sudah tersedia; tidak ada file yang perlu dibuat."
else
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  SCAFFOLD="$TMP_DIR/flutter_scaffold"

  echo "Membuat scaffold Flutter sementara untuk mengambil file Gradle wrapper..."
  flutter create "$SCAFFOLD" \
    --org tech.frostbyte \
    --project-name frost_theme \
    --platforms=android \
    --no-pub

  if [[ ! -f "$SCAFFOLD/android/gradlew" || ! -f "$SCAFFOLD/android/gradle/wrapper/gradle-wrapper.jar" ]]; then
    echo "Error: Flutter tidak menghasilkan file Gradle wrapper yang dibutuhkan." >&2
    exit 1
  fi

  mkdir -p "$WRAPPER_DIR"
  install -m 0755 "$SCAFFOLD/android/gradlew" "$ANDROID_DIR/gradlew"
  if [[ -f "$SCAFFOLD/android/gradlew.bat" ]]; then
    install -m 0644 "$SCAFFOLD/android/gradlew.bat" "$ANDROID_DIR/gradlew.bat"
  fi
  install -m 0644 \
    "$SCAFFOLD/android/gradle/wrapper/gradle-wrapper.jar" \
    "$WRAPPER_DIR/gradle-wrapper.jar"

  echo "Gradle wrapper dibuat. File konfigurasi proyek yang sudah ada tidak diubah."
fi

printf '\nSetup selesai. Jalankan dari direktori frost-theme:\n'
printf '  flutter pub get\n'
printf '  flutter analyze\n'
printf '  flutter test\n'
printf '  flutter build apk --release\n'
printf '\nPastikan Android SDK siap (flutter doctor -v); android/local.properties dibuat lokal dan tidak perlu di-commit.\n'
