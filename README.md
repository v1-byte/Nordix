# Nordix

Linux-style environment on Android, powered by Flutter.

## Nordix (main app)

Terminal Linux (proot) dan FORGE SEC-OPS dalam satu APK.

## Build dari clone bersih

Prasyarat: Flutter SDK (Dart SDK ikut bersama Flutter), Android Studio/Android SDK, dan Android SDK licenses yang sudah disetujui. Periksa kesiapan toolchain dengan `flutter doctor -v`.

```bash
git clone https://github.com/v1-byte/Nordix.git
cd Nordix/frost-theme
./tool/setup.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk build/app/outputs/flutter-apk/nordix.apk
```

APK hasil build tersedia sebagai `build/app/outputs/flutter-apk/nordix.apk`.

`tool/setup.sh` hanya mengambil file Gradle wrapper yang belum ada dari scaffold Flutter sementara. Skrip tidak menjalankan `flutter create .` pada source proyek dan tidak menimpa konfigurasi Android, Manifest, atau kode Kotlin. File `android/local.properties` berisi lokasi SDK lokal, dibuat oleh Flutter saat build dan tidak boleh di-commit.

Untuk panduan setup Android, izin Shizuku, dan troubleshooting, lihat [`frost-theme/docs/SETUP.md`](frost-theme/docs/SETUP.md).

## Struktur penting

- `frost-theme/lib/auth/` — layar Login/Daftar dan Beranda Nordix (aset di `frost-theme/assets/nordix/`)
- `frost-theme/lib/` — UI Flutter (S-Terminal, Desktop, Pengaturan, SEC-OPS)
- `frost-theme/android/` — embedding Flutter + Kotlin native (Shizuku, overlay, proot, stats)
- `frost-theme/engine/` — (opsional) mesin Nordix lengkap dari ZIP lama

**Status:** kerangka awal; build dan fungsi aplikasi belum diverifikasi penuh di perangkat fisik.

Frostbyte Technologies
