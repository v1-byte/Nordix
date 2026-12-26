# Tema seluruh sistem (tanpa aplikasi pihak ketiga)

Butuh Android 12+. Aktivasi cukup sekali; izin tetap ada setelah reboot (hilang bila app di-uninstall).

## Aktivasi tanpa komputer
1. Sambungkan HP ke Wi-Fi.
2. Aktifkan Opsi pengembang (ketuk "Nomor versi" 7 kali).
3. Di Opsi pengembang, aktifkan "Debugging nirkabel". Di Realme, aktifkan juga "Disable permission monitoring".
4. Di Nordix: pilih tema, Terapkan, "Aktifkan warna sistem", Mulai.
5. Buka "Debugging nirkabel", pilih "Sambungkan perangkat dengan kode penyambungan".
6. Jangan tutup dialognya. Tarik notifikasi Nordix, ketik 6 digit kode, kirim.
7. Setelah notifikasi "Berhasil", Debugging nirkabel boleh dimatikan.

## Cadangan lewat komputer

    adb shell pm grant tech.frostbyte.frosttheme android.permission.WRITE_SECURE_SETTINGS

## Cakupan
Berubah: warna Material You (panel cepat, tombol, aplikasi yang mendukung) dan wallpaper.
Tidak berubah: ikon semua aplikasi, tata letak sistem, font, serta aplikasi yang tidak memakai warna dinamis.
"Kembalikan beranda asli" memulihkan warna sebelumnya.

## Pihak ketiga
libadb-android (Apache-2.0 atau GPL-3.0; memakai spake2-java LGPL-3.0 dan BouncyCastle) serta Conscrypt (Apache-2.0).
