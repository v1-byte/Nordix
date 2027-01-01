# Integrasi Engine Nordix → Frost Theme

## Pendekatan

Frost Theme **tidak** menyalin seluruh service `com.linuxphone.os` (agar tidak bentrok package & Flutter Application).

Sebagai gantinya dipakai **EngineController** ringan di package `tech.frostbyte.frosttheme`:

| Fitur | Cara |
|-------|------|
| Status proot / rootfs / VNC / SSH / bridge | `NativeBridge.engineStatus()` |
| Pastikan VNC (:5901) | `NativeBridge.ensureVnc()` → jalankan `ensure-vnc.sh` di dalam proot |
| Start desktop (XFCE/VNC) | `NativeBridge.startDesktop()` |
| Pastikan SSH | `NativeBridge.ensureSsh()` |
| Script engine | Disalin dari `android/app/src/main/assets/scripts/` → `/opt/nordix/scripts` di rootfs |

## MethodChannel baru

```
engineStatus  → Map {prootOk, rootfsInstalled, vnc, ssh, bridgeFiles, distro, rootfsPath}
ensureVnc     → String (log / hasil)
startDesktop  → String
ensureSsh     → String
```

## Alur pemakaian

1. Install rootfs (`installRootfs`)
2. (Opsional) `ensureVnc` / `startDesktop` / `ensureSsh`
3. `EngineMonitor` otomatis memakai `engineStatus` native sebagai sumber utama

## Script yang dibawa

Dari `engine/linux-engine/scripts/`:

- `ensure-vnc.sh`
- `start-desktop.sh`
- `ensure-sshd.sh`
- `android-bridge-status.sh`
- `xstartup`

## Yang belum diintegrasikan (sengaja)

- `LinuxEngineService` foreground service penuh
- `EngineWatchdog` auto-restart service (bisa ditambahkan nanti di MainActivity)
- `VncCanvasView` / `RfbClient` (viewer VNC native) — bisa ditambah sebagai layar Flutter terpisah
- RootfsManager / ProotManager engine (Frost memakai `LinuxEnv` yang lebih sederhana)

## Langkah selanjutnya (opsional)

1. Tambah tombol di Settings / S-Terminal: "Start Desktop" & "Ensure VNC"
2. Embed `VncCanvasView` atau pakai WebView/VNC client Flutter
3. Jalankan `EngineWatchdog`-style polling di Dart (sudah ada di `EngineMonitor`)
EOF
