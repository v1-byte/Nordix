# Desktop / VNC Viewer

## Yang sudah ada (2026-12-20)

- Tab **Desktop** di navigasi bawah
- Status proot / rootfs / VNC :5901
- Password VNC persisten (`SharedPreferences` key `frost_vnc_password`)
- Password dikirim ke native sebagai `VNC_PASS` → script `ensure-vnc.sh` / `start-desktop.sh`
- Tombol **Ensure VNC** dan **Start Desktop**
- Area placeholder viewer (siap diisi noVNC / RFB canvas)

## Cara pakai

1. Pastikan rootfs terpasang (tab S-Terminal atau Pengaturan).
2. Buka tab **Desktop**.
3. Tekan **Ensure VNC** atau **Start Desktop**.
4. Salin password → buka klien VNC eksternal (AVNC, bVNC, RealVNC Viewer) ke `127.0.0.1:5901`.

## Langkah berikutnya (viewer internal)

1. Bundle noVNC assets + WebView, atau
2. PlatformView native (VncCanvasView / RfbClient), atau
3. Pure-Dart RFB client (lebih berat).

Struktur halaman sudah menyiapkan area fullscreen 9:16 untuk viewer.

## File terkait

| File | Peran |
|------|--------|
| `lib/terminal/desktop_panel.dart` | Panel Desktop di layar Terminal |
| `lib/core/native_bridge.dart` | `ensureVnc(password:)`, `startDesktop(password:)` |
| `EngineController.kt` | Terima `VNC_PASS`, jalankan script |
| `MainActivity.kt` | Teruskan argumen `password` |
| `assets/scripts/ensure-vnc.sh` | Membaca `$VNC_PASS` |
