# Perbaikan terminal (S-Terminal)

## Terminal siap pakai
Sesi pertama menjalankan `nordix-setup` otomatis (perlu internet): bash, git, curl, nano, vim, python3, pip, openssh, htop, tmux, dll. Bila gagal, dicoba lagi di sesi berikutnya.

| Perintah | Fungsi |
|---|---|
| `nordix-setup` | Pasang/perbaiki paket dasar |
| `nordix-setup dev` | Tambah nodejs, npm, compiler |
| `nordix-setup desktop` | Tambah XFCE + VNC |

- Pengguna shell adalah **root semu** (proot `-0`): cukup untuk `apk`, tidak memberi root Android. `sudo` tersedia dan hanya meneruskan perintah.
- SSH: port **8022**, login root hanya dengan kunci (`/root/.ssh/authorized_keys`).
- Belum diuji di perangkat.

Belum dikompilasi atau dijalankan (tidak ada Flutter/Kotlin di lingkungan kerja). Jalankan `flutter analyze` dan `flutter test`, lalu uji di perangkat.

## Masalah yang diperbaiki
| Area | Sebelum | Sekarang |
|---|---|---|
| `MainActivity.kt` | Satu thread untuk semua panggilan native; unduh rootfs atau `desktop` membekukan statistik, overlay, status | Panggilan Linux/engine berjalan di pool terpisah |
| `EngineController.kt` | `bash` dipanggil di Alpine (tidak ada); PATH Android bocor ke rootfs; `start-desktop.sh` tidak pernah selesai dan memblokir | Skrip dijalankan terlepas, log ke `<tmp>/engine-<nama>.log`, kesiapan dinilai dari port (VNC 5901, SSH 22/2222/8022), `bash` dipasang lewat `apk` bila hilang, `env -i` + PATH rootfs, batas waktu, petunjuk `apk add tigervnc xfce4 dbus` |
| `LinuxEnv.kt` | Kegagalan pasang rootfs dikembalikan sebagai teks biasa lalu ditampilkan "[OK]" | Kegagalan dilempar sebagai galat; Dart menampilkannya sebagai `[ERR]` |
| `terminal_page.dart` | Satu shell, tidak bisa dimulai ulang, ukuran PTY awal salah, tanpa salin/tempel, `setState` setelah dispose | Hingga 4 sesi (tab), tombol Mulai ulang, ukuran PTY dikirim ulang, Salin/Tempel, A−/A+ (tersimpan), ^Z/^L, penjagaan `mounted`, pesan galat pemasangan |
| `terminal_hub.dart` | Shell dan jembatan `forge` dimulai saat aplikasi dibuka | Dimulai saat tab shell pertama kali dibuka; pemantau engine tetap berjalan sejak hub dibuka |
| `forge_bridge.dart` | Galat internal tidak dibalas (skrip menunggu 15 dtk); sisa berkas lama; batas waktu 15 dtk untuk `vnc`/`desktop`/`install-rootfs` | Selalu membalas, bersihkan sisa berkas, batas 60 dtk (`vnc`, `desktop`, `ssh`, `scan`) dan 10 mnt (`install-rootfs`) |
| Konsol SEC-OPS | `[OK]` untuk hasil gagal; `scan` yang gagal membuat input terkunci | Galat tampil `[ERR]` berbaris; kunci dilepas |
| `linux_env.dart` | Env shell minim | Tambah `USER`, `LOGNAME`, `SHELL`, `TMPDIR`, `COLORTERM`; `shellArgs` bisa dites |

## Belum / perlu diuji di perangkat
- `libproot.so` (green-green-avk, 2023) belum terbukti jalan di Android 15 / Realme; lihat `jniLibs/arm64-v8a/README.md` untuk cadangan `libproot_userland.so`.
- `--kill-on-exit` sengaja tidak dipakai: dukungannya di fork proot ini belum dipastikan. Menutup sesi mematikan proot, tetapi proses anak bisa tertinggal.
- VNC/XFCE di Alpine butuh paket tambahan (`apk add tigervnc xfce4 dbus`); skrip engine masih bergaya Debian.
- Progres unduhan rootfs belum dikirim ke Dart (hanya `Log.i` di Kotlin).

## Perbaikan tampilan (UI)
- **Pengalih tetap SEC-OPS | SHELL** di atas hub (`terminal_hub.dart`), menggantikan chip kecil "◂ SEC-OPS". Perintah `shell` tetap bisa dipakai.
- **Satu gaya terminal:** konsol SEC-OPS kini memakai warna latar, bingkai, dan font 12,5 yang sama dengan shell; tinggi mengikuti ~36% layar (minimal 208 px); simpanan baris 120 -> 500; ada chip **salin** untuk seluruh isi konsol.
- **Baris tombol dikelompokkan:** baris utama (Esc Tab Ctrl Alt | panah | ^C), tombol **⋯** membuka baris tambahan (Home/End/PgUp/PgDn | ^D ^Z ^L | simbol | A−/A+). Salin dan Tempel jadi ikon di sebelah tab.
- **Tab sesi:** titik status (hijau berjalan, merah gagal), tekan lama untuk ganti nama, tombol × pada tab aktif, dengan konfirmasi bila shell masih berjalan.
- Belum dilihat di layar nyata: periksa tinggi bilah atas (inset status bar), tampilan saat keyboard muncul, dan landscape.
