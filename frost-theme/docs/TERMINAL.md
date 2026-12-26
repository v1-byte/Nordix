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
- **Baris tombol dikelompokkan:** baris utama (Esc Tab Ctrl Alt | panah | ^C), tombol **⋯** membuka baris tambahan (navigasi halaman, kontrol, simbol, ukuran font).
- **Tab sesi:** titik status (hijau berjalan, merah gagal), tekan lama untuk ganti nama, tombol × pada tab aktif, dengan konfirmasi bila shell masih berjalan.
- Belum dilihat di layar nyata: periksa tinggi bilah atas (inset status bar), tampilan saat keyboard muncul, dan landscape.

## Tab Termux (pkg) — ditambahkan

Satu APK kini punya dua lingkungan yang dipilih per tab di bilah judul terminal
(`TERMUX ▾` / `LINUX ▾`, tersimpan): **Termux** (`pkg`/apt) dan **Linux Alpine**
(proot, `apk`, root semu). Sesi tiap lingkungan terpisah dan tetap hidup saat
berganti tab.

### Keputusan teknis: bootstrap resmi lewat proot + bind
Bootstrap Termux resmi **tidak bisa dipindah** ke package `tech.frostbyte.frosttheme`:
shebang skrip (`#!/data/data/com.termux/files/usr/bin/bash`), RUNPATH biner
(`/data/data/com.termux/files/usr/lib`), symlink absolut di `SYMLINKS.txt`, dan
repo apt semuanya mengarah ke prefix resmi. Karena itu bootstrap resmi
**dijalankan lewat proot dengan prefix di-bind ke path aslinya**
(`-b <prefix>:/data/data/com.termux/files/usr`), sehingga `pkg install`
benar-benar bisa memasang paket dari repo resmi apa adanya. Membangun ulang
bootstrap (prefix sendiri) ditolak: butuh repo paket sendiri yang harus
dipelihara terus. Menurunkan `targetSdk` juga ditolak (merusak fitur lain).

- **Tanpa `-0`** untuk Termux: `pkg` menolak jalan sebagai root. Tab Alpine
  tetap `-0` (root semu) agar `sudo id` menampilkan `uid=0`. Tidak ada yang
  mengklaim root Android asli.
- **Android 10+ (W^X)**: biner guest dimuat proot lewat loader dari
  `nativeLibraryDir` (bukan `execve` langsung dari folder data), ditambah
  `LD_PRELOAD=libtermux-exec-ld-preload.so` di dalam guest. Pola yang sama
  yang membuat tab Alpine bisa jalan.
- **Instalasi pertama**: bootstrap (aarch64, ±36 MB) diunduh saat tab Termux
  pertama dibuka, diverifikasi SHA-256
  (`72825dd5…309`, rilis `bootstrap-2026.12.20-r1+apt.android-7`), diekstrak
  ke `files/termux-env/prefix`, symlink dibuat dari `SYMLINKS.txt`. Bila
  internet putus di tengah, tekan **Coba lagi** — tidak memasang ulang dari
  nol bila prefix sudah valid. Setelah terpasang, menutup/membuka aplikasi
  tidak memasang ulang.
- **Lisensi**: lihat `docs/THIRD-PARTY-NOTICES.md` (Termux GPL, proot
  GPL/MIT sesuai build, Alpine MIT).

### Belum terverifikasi di perangkat (jujur)
- Seluruh jalur Termux-via-proot di atas **belum dijalankan di HP Android 15
  (Realme C53)** — tidak ada emulator/KVM di lingkungan build. Yang sudah
  terbukti di sandbox Linux arm64: struktur bootstrap, symlink, dan bahwa
  binernya butuh interpreter Android `/system/bin/linker64` (ada native di
  HP, tidak ada di sandbox glibc). Uji wajib di HP: `pkg update && pkg install
  python`, `python -V`, tutup-buka aplikasi, dan putus-nyambung internet
  saat unduh pertama.
- Tab Alpine (`apk update && apk add git`, `sudo id` → `uid=0`) juga masih
  perlu verifikasi on-device yang sama.
