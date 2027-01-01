# Tahap: Android tampil seperti distro Linux

Target: semua gaya (GNOME/Ubuntu, KDE Plasma, XFCE, tiling) dan semua bagian, bertahap.

## Tahap 1 - Warna sistem (tanpa root, Shizuku)
- Tema per distro di `assets/themes/`: gnome_adwaita, ubuntu_yaru, kde_breeze, xfce_greybird, tiling_catppuccin, tiling_gruvbox.
- Diterapkan sebagai fabricated overlay warna sistem, satu overlay per resource (`frost_system_accent1_500`, dst).
- Status: kode sudah dirapikan dan alat uji tersedia (`tool/verify-overlay.sh`, tombol "Tes overlay"). Hasil di Realme UI 6.0 BELUM dijalankan; lihat `docs/OVERLAY-TEST.md`.
- Selesai bila: pilih tema di app, warna Pengaturan/notifikasi/quick settings berubah.

## Tahap 2 - Ikon dan font
- Paket ikon bergaya distro (Papirus/Yaru/Breeze) dan font (Ubuntu, Cantarell, Noto/Fira).
- Ikon sistem penuh butuh launcher atau icon pack. Font sistem di Realme UI terbatas tanpa root.

## Tahap 3 - Launcher/desktop distro
- Status: dasar launcher sudah ada (lihat `docs/LAUNCHER.md`): bisa dipilih sebagai peluncur utama, laci aplikasi, dock yang membuka aplikasi. Belum: widget Android asli, ikon di layar utama, gestur, dan desktop Linux (engine).
- Launcher Flutter dengan panel atas/bawah, dock, menu aplikasi, dan workspace per gaya (GNOME overview, KDE panel, XFCE panel, tiling).
- Jendela desktop Linux asli lewat `engine/` (proot + VNC/XFCE).

## Tahap 4 - Aplikasi dan Pengaturan bergaya distro
- Aplikasi Frost sendiri (terminal, file manager, pengaturan) memakai tema aktif.
- Pengaturan bawaan Android tidak bisa diubah tata letaknya tanpa root.

- S-Terminal (terminal lengkap): tab S-Terminal menggabungkan shell Linux (proot) dan FORGE SEC-OPS (`docs/SECOPS.md`). Belum: warna terminal mengikuti tema aktif, tab/sesi shell ganda.

## Tahap 5 - Root (opsional)
- `overlays/` (RRO statis), `xposed-module/` (hook SystemUI), `magisk-module/`: status bar, quick settings, dan tata letak Pengaturan.

## Belum diverifikasi
- Sintaks fabricate di Android 15 Realme UI 6.0, nama resource SystemUI, dan palet HCT pengganti HSL sederhana.
