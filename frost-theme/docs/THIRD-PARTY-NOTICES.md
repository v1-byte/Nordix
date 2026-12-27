# Pemberitahuan Pihak Ketiga (Third-Party Notices)

Frost Theme (Nordix) memakai komponen berikut. Lisensi masing-masing tetap
berlaku dan teksnya disertakan di bawah / di lokasi yang disebut.

## Termux — bootstrap resmi (aarch64)

- Sumber: proyek Termux (`termux/termux-packages`), rilis bootstrap
  `bootstrap-2026.12.20-r1+apt.android-7`, berkas `bootstrap-aarch64.zip`
  (SHA-256 `72825dd591bf09d412bc0f0f1f911c2971a121d9aa8c67e4651d4a595f651309`).
- Aplikasi ini **mengunduh** bootstrap resmi tersebut saat pertama kali tab
  Termux dibuka, memverifikasi SHA-256-nya, lalu menjalankannya lewat proot
  dengan prefix di-bind ke `/data/data/com.termux/files/usr`. Bootstrap
  tidak dibundel di dalam APK.
- Termux adalah perangkat lunak bebas: kode Termux dilisensikan di bawah
  **GPL-3.0** (lihat <https://github.com/termux/termux-app/blob/master/LICENSE.md>
  dan <https://github.com/termux/termux-packages>), sedangkan banyak paket
  di dalamnya memiliki lisensi bebas masing-masing (tercantum per paket di
  repo Termux). Distribusi ulang bootstrap tunduk pada lisensi tersebut;
  kode sumber tersedia di <https://github.com/termux/termux-packages> dan
  <https://github.com/termux/termux-app>.
- `pkg`/`apt` di dalam tab Termux memakai repo resmi Termux
  (`https://packages-cf.termux.dev/apt/termux-main/`), bukan repo khusus
  Frost Theme.

## proot (libproot.so / libproot_loader.so)

- Biner yang dibundel di `android/app/src/main/jniLibs/arm64-v8a/` berasal
  dari build **proot-android oleh green-green-avk (2023)** — lihat
  `LICENSE-build-proot-android.txt` di folder yang sama (MIT).
- proot hulu (`proot-me/proot`) dilisensikan di bawah **GPL-2.0-or-later**
  (teks: `COPYING` di repo hulu, <https://github.com/proot-me/proot>).
  Bila biner diganti dengan build hulu, GPL-2.0 berlaku penuh.
- proot dipakai untuk memetakan path dan memalsukan uid (khusus tab
  Alpine, `-0`). Ia **bukan** root Android; tidak ada klaim root asli.

## Alpine Linux (minirootfs, tab Linux)

- Tab Alpine memakai rootfs resmi Alpine (`alpine-minirootfs-3.20.3-aarch64`)
  yang diunduh/di bundel seperti sebelumnya; Alpine dilisensikan di bawah
  **MIT** (lihat <https://gitlab.alpinelinux.org/alpine/infra/alpine-toolkit>).

## Debian 12 (rootfs di dalam APK)

- `assets/debian-rootfs.bin` dibuat dengan debootstrap dari repo resmi Debian bookworm.
- Tiap paket memakai lisensinya sendiri (banyak di antaranya GPL); teksnya ada di
  `/usr/share/doc/<paket>/copyright` di dalam rootfs.
- Kode sumber: <https://sources.debian.org/>. Cara membangun: `tool/build-debian-rootfs.sh`.

## Flutter & plugin

- Flutter SDK (BSD-3-Clause), `xterm`, `flutter_pty`, dan plugin lain
  mengikuti lisensi masing-masing di pub.dev / repo mereka.

> Catatan: Frost Theme adalah aplikasi terpisah dan **bukan** Termux resmi.
> Nama "Termux" dipakai untuk menyebut lingkungan/paketnya sebagaimana
> adanya (bootstrap resmi yang tidak dimodifikasi selain dijalankan lewat
> proot dari aplikasi ini).
