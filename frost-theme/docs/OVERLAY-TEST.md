# Tes overlay warna sistem (Tahap 1) di Realme UI 6.0

Dua jalur uji. Jalur A tidak butuh build app, jadi coba itu dulu.

## A. Skrip di perangkat (`tool/verify-overlay.sh`)
Shizuku harus sudah berjalan.

    adb push tool/verify-overlay.sh /data/local/tmp/
    adb shell sh /data/local/tmp/verify-overlay.sh

Tanpa komputer: jalankan lewat `rish` dari Shizuku (`rish -c 'sh /data/local/tmp/verify-overlay.sh'`).
Tambahkan `--keep` untuk membiarkan overlay uji aktif (aksen sistem jadi magenta) agar bisa dicek mata.
Rollback manual: `cmd overlay disable --user current com.android.shell:frost_verify_accent1_500`.

Skrip menguji berurutan: lingkungan, `cmd overlay help`, `fabricate`, `enable`, `list`, `lookup`, `disable`.

## B. Tombol "Tes overlay" di app (tab Tema)
Menjalankan langkah yang sama lewat jalur kode produksi (ShellRunner, OverlayController). Jika A lolos tetapi B gagal,
masalahnya ada di Shizuku.newProcess/izin, bukan di sintaks overlay.

## Membaca hasil
| Gejala | Artinya | Tindakan |
|---|---|---|
| help tidak menyebut `fabricate` | ROM tidak mendukung lewat shell | Tahap 1 tidak bisa; pindah ke jalur root (Tahap 5) |
| `fabricate` ditolak | Sintaks atau izin berbeda di ROM ini | Kirim teks galatnya; sintaks di `OverlayCommands.fabricate()` |
| `fabricate` OK tetapi `list` tidak menampilkannya | Format keluaran `list` berbeda | Kirim cuplikan list; parser di `OverlayCommands.parseOwned()` |
| `enable` OK, `lookup` OK, tetapi Pengaturan tidak berubah | Overlay bekerja; UI Realme/ColorOS tidak memakai `system_accent*` | Batasan ROM, bukan bug kode. Lihat bagian bawah |
| Semua OK dan warna panel notifikasi/tombol sistem berubah | Tahap 1 terverifikasi | Lanjut ke langkah 5 |

## Yang diperbaiki di kode sebelum uji ini
1. **Satu nama untuk semua resource.** `fabricate` hanya menulis satu resource per panggilan, dan nama yang sama
   menimpa overlay sebelumnya. Kode lama memanggilnya 39 kali dengan nama yang sama, jadi paling banyak satu warna
   yang bertahan. Sekarang setiap resource punya overlay sendiri (`frost_system_accent1_500`, dst).
2. **Sisa tema lama.** Pindah tema kini mematikan overlay `frost_*` yang tidak dipakai tema baru.
3. **Pembersihan tidak hilang saat app ditutup.** Daftar overlay dibaca dari `cmd overlay list`, bukan hanya memori.
4. **Validasi masukan** sebelum `sh -c` (resource, type, value), agar tidak bisa menyisipkan perintah.
5. **ShellRunner**: cek Shizuku aktif dan izin dulu, baca stdout/stderr bersamaan (tanpa macet), batas waktu 20 detik.
6. `pubspec.yaml`: batas SDK dinaikkan ke 3.6 karena `Color.toARGB32()` baru ada di Flutter 3.27.

## Risiko yang tidak bisa dipastikan dari kode
- Realme UI 6.0 (ColorOS 15) memakai pustaka warna sendiri (COUI). Sebagian layar Pengaturan bisa tidak mengikuti
  `system_accent*`. Hanya cek visual di perangkat yang bisa memastikan.
- ThemeOverlayController milik SystemUI dapat menulis ulang warna dinamis saat wallpaper berubah.
- Fabricated overlay milik shell biasanya hilang setelah reboot; setelah reboot, Shizuku harus dimulai ulang dan tema diterapkan lagi.
- Build rilis: R8 dapat menghapus `Shizuku.newProcess`. Tambahkan ke `android/app/proguard-rules.pro`:
  `-keep class rikka.shizuku.** { *; }`
  (Sudah ditambahkan: `android/app/proguard-rules.pro`, dirujuk dari `build.gradle.kts`. Cek ulang di APK rilis.)
- Pemanggilan `ShellRunner` lewat refleksi tetap sementara; target jangka panjang adalah Shizuku UserService.
