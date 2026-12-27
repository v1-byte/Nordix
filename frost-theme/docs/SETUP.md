# Setup dan build

## Prasyarat

- Flutter SDK 3.6 atau lebih baru (Dart SDK disertakan bersama Flutter).
- Android Studio/Android SDK, Android SDK Platform-Tools, dan Build-Tools.
- Lisensi Android SDK sudah diterima (`flutter doctor --android-licenses`).
- Untuk menjalankan aplikasi, emulator Android atau perangkat Android dengan USB/wireless debugging.

Periksa toolchain sebelum memulai:

```bash
flutter doctor -v
```

## Build dari clone bersih

```bash
git clone https://github.com/v1-byte/Nordix.git
cd Nordix/frost-theme
./tool/setup.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

APK ada di `build/app/outputs/flutter-apk/app-release.apk`.

### Apa yang dilakukan setup

`tool/setup.sh` memeriksa Flutter SDK dan konfigurasi wrapper yang telah dicatat di repo. Jika file wrapper (`android/gradlew` dan `android/gradle/wrapper/gradle-wrapper.jar`) belum ada, skrip membuat scaffold Flutter sementara dan menyalin hanya file wrapper yang hilang. Skrip tidak menjalankan `flutter create .` di source proyek, tidak mengganti `gradle-wrapper.properties`, Gradle project files, Manifest, atau kode Kotlin.

Flutter mengisi `android/local.properties` dengan lokasi SDK pada komputer lokal saat proses build. File ini memang diabaikan Git dan tidak boleh di-commit. Jangan menyalin `local.properties` dari komputer lain.

Konfigurasi Gradle untuk ABI `arm64-v8a`, Shizuku, JNI packaging, dan desugaring sudah berada di `android/app/build.gradle.kts`; tidak perlu patch manual.

## Menjalankan pada perangkat

```bash
flutter devices
flutter run
```

Target awal pengujian adalah Realme C53, Android 15 (Realme UI 6.0). Untuk Shizuku, pasang aplikasinya, aktifkan Opsi Pengembang > Debugging nirkabel, lalu lakukan pairing dan mulai Shizuku. Setelah reboot, Shizuku perlu dimulai ulang.

## Hal yang perlu diuji

- Izin Shizuku dan status koneksi.
- Penerapan overlay tema dan tombol pemulihan ke bawaan.
- Launcher, daftar aplikasi, serta statistik sistem.
- Unduhan rootfs saat first-run dan terminal proot (perlu jaringan).
- Perilaku aplikasi di perangkat target dan setelah reboot.

Aplikasi masih kerangka awal dan belum diuji penuh di perangkat fisik.

## Phantom process killer (Android 12+)

Eksperimen berikut dapat dicoba dari Shizuku shell/ADB. Verifikasi dampaknya di ROM target; vendor dapat menerapkan kebijakan berbeda.

```sh
settings put global settings_enable_monitor_phantom_procs false
device_config set_sync_disabled_for_tests persistent
device_config put activity_manager max_phantom_processes 2147483647
```

## Rollback overlay

Tombol **Kembalikan ke bawaan** menghapus semua overlay buatan aplikasi. Jika tampilan bermasalah, reboot perangkat; fabricated overlay tidak bertahan setelah reboot pada banyak versi Android, tetapi perilakunya perlu diverifikasi di perangkat target.

## Release signing

Konfigurasi saat ini menggunakan debug signing untuk memudahkan build awal. Jangan distribusikan APK ini sebagai release publik. Untuk rilis, buat signing key sendiri, simpan kredensial di luar repository, lalu tambahkan konfigurasi signing release yang aman.

## Kunci tanda tangan untuk CI

Tanpa kunci tetap, tiap build CI memakai kunci acak sehingga APK baru tidak bisa menimpa yang lama.
Buat sekali (simpan berkasnya baik-baik, jangan di-commit):

```bash
keytool -genkeypair -keystore debug.keystore -storepass android -keypass android \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
base64 -w0 debug.keystore
```

Tempel hasil base64 ke GitHub: Settings > Secrets and variables > Actions > `DEBUG_KEYSTORE_BASE64`.
