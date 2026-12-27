# Catatan Build Frost Theme

## Status saat ini

Struktur Flutter Android lengkap + perbaikan prioritas 2/3/4/5/6:

### Sudah ada
- Android Gradle lengkap (desugaring, abiFilters arm64, useLegacyPackaging)
- LinuxEnv: progress download, wipe, distro-ready, SHA-256 ready
- Asset offline: `assets/geo/countries.geojson` + font JetBrains Mono & Barlow Condensed
- Engine Nordix terintegrasi ringan (`EngineController`, script VNC/SSH/desktop)
- Settings UI: status engine + tombol Install / Ensure VNC / Start Desktop / Ensure SSH / Wipe
- MethodChannel: engineStatus, ensureVnc, startDesktop, ensureSsh, wipeRootfs
- Viewer VNC di dalam app (`lib/terminal/vnc_viewer.dart`)

### Cara build
```bash
cd frost-theme
flutter pub get
flutter build apk --release
```

### Asset (sudah di-commit)
- `assets/geo/countries.geojson` (Natural Earth)
- `google_fonts/*.ttf` (Barlow Condensed + JetBrains Mono)

Kalau perlu unduh ulang: `bash tool/fetch_assets.sh`

### Belum
- Tes di perangkat fisik (Realme C53 / Android 15)
- Full root overlays (Tahap 5)

Frostbyte Technologies
