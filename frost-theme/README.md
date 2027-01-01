# Nordix

Terminal Linux (proot) dalam satu APK. Flutter untuk UI, Kotlin untuk akses sistem (Shizuku, overlay, proot).

Target awal: Realme C53, Android 15 (Realme UI 6.0).

**S-Terminal** menyediakan shell Linux proot dengan tombol Esc/Ctrl/Alt/Tab/panah dan **FORGE SEC-OPS** (peta ancaman, grafik, konsol `status`/`scan`/`map zoom`). Menekan tab S-Terminal membuka SEC-OPS; perintah `shell` membuka shell Linux. Di shell Linux tersedia perintah `forge` (`forge status`, `forge scan`, `forge map zoom in`, `forge help`). Lihat `docs/SECOPS.md`.

Mesin Linux dari Nordix (tanpa UI) ada di `engine/`, lihat `engine/README.md`. Rencana distro Linux ada di `docs/TAHAP.md`.

## Build APK dari clone bersih

Prasyarat: Flutter SDK 3.6 atau lebih baru, Android Studio/Android SDK yang berfungsi, dan lisensi Android SDK yang sudah disetujui. Jalankan `flutter doctor -v` untuk memeriksa toolchain.

```bash
./tool/setup.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk build/app/outputs/flutter-apk/nordix.apk
```

APK release bernama `nordix.apk` tersedia di `build/app/outputs/flutter-apk/nordix.apk`. Setup hanya perlu dijalankan saat clone tidak memiliki Gradle wrapper; skrip mengambil wrapper dari scaffold sementara dan tidak menjalankan `flutter create .` pada proyek ini. File Android lokal seperti `android/local.properties` tidak di-commit.

Untuk detail izin Shizuku, integrasi native, dan troubleshooting, lihat `docs/SETUP.md` dan `docs/ARSITEKTUR.md`.

**Status:** kerangka awal; belum dites penuh di perangkat fisik. APK release saat ini menggunakan debug signing dan tidak untuk distribusi publik tanpa konfigurasi signing sendiri.

Frostbyte Technologies · frostbyte.tech · Innovate • Build • Connect

**Pihak ketiga:** biner proot (`android/app/src/main/jniLibs/arm64-v8a/`) berasal dari green-green-avk/build-proot-android (skrip MIT; PRoot GPL-2.0) — rincian di README folder itu.
