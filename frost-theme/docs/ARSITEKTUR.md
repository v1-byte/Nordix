# Arsitektur

Flutter (UI) <-- MethodChannel `tech.frostbyte.frosttheme/system` --> Kotlin

| Modul Flutter | Tugas | Native |
|---|---|---|
| `lib/terminal/` | xterm + flutter_pty menjalankan proot | `LinuxEnv` (path, unduh rootfs) |
| `lib/terminal/terminal_hub.dart` | tab S-Terminal: membuka SEC-OPS lebih dulu; `shell` -> shell Linux; tombol kembali | - |
| `lib/secops/` | FORGE SEC-OPS: data simulasi/WebSocket, peta flutter_map, grafik, konsol perintah (Riverpod) | notifikasi lokal |
| `lib/settings/` | status/izin Shizuku, panduan | `ShizukuBridge` |

Tahap 1 (tanpa root): fabricated overlay warna sistem via Shizuku.
Tahap 2 (root): `overlays/` (RRO statis) + `xposed-module/` (hook SystemUI) + `magisk-module/`.

## Yang belum ada / harus diverifikasi
- Sintaks `cmd overlay fabricate` pada Android 15 Realme UI 6.0
- Overlay hanya mengubah warna sistem; ikon status bar dan layout butuh tahap root
- Migrasi `ShellRunner` ke Shizuku UserService
- Palet tonal HCT (Material Color Utilities) menggantikan HSL sederhana
- Verifikasi checksum rootfs, pilihan distro, progres unduhan

`lib/main.dart` memanggil `bootstrapSecOps()` lalu membungkus app dengan `UncontrolledProviderScope`; Riverpod hanya dipakai modul `secops`, modul Frost lain tetap StatefulWidget.

**Perintah `forge` di shell Linux:** `lib/terminal/forge_bridge.dart` memasang skrip `/usr/local/bin/forge` ke rootfs dan mengikat folder `<tmp>/forge-bridge` ke `/forge-bridge`. Skrip menulis `req.<id>`; aplikasi (poll 200 ms, hanya selama tab Linux aktif) menjalankan `runCommand` SEC-OPS dan menulis `res.<id>` berisi keluaran ber-ANSI. `forge scan` menambah log/grafik di dashboard, `forge map zoom in/out` menggeser peta.

**Terminal/engine -> SEC-OPS:** `dataSourceProvider` membungkus sumber data (simulator atau WebSocket) dengan `FrostDataSource` (`lib/secops/data/frost_data_source.dart`). Yang nyata: titik terbaru grafik Trafik = throughput jaringan perangkat (`SystemStatsService`), dan Log memuat peristiwa shell Linux (mulai/berhenti), pemasangan rootfs, setiap perintah `forge ...`, serta peringatan CPU>90% / RAM>92% / baterai<15%. Perintah `sys` (konsol) dan `forge sys` (shell) menampilkan status perangkat nyata. Peta, ancaman, dan hitungan serangan tetap dari sumber dalam (simulasi / server). Status engine Kotlin (`EngineWatchdog`, VNC) belum disambungkan karena belum ada saluran Dart-nya.

**Engine & scan nyata:** `lib/terminal/engine_status.dart` (`EngineMonitor`, poll 10 dtk) membaca proot (berkas `libproot*.so`), rootfs, shell, VNC :5901, SSH (22/2222/8022), dan berkas jembatan jaringan `/run/android-*`; perubahan status masuk Log SEC-OPS, ringkasannya lewat perintah `engine` / `forge engine`. Perintah `scan` kini memindai port TCP sungguhan ke 127.0.0.1 (`lib/secops/data/port_probe.dart`); hanya port terbuka yang menambah hitungan di dashboard. Tanpa `libproot.so`, shell menampilkan pesan diagnostik, bukan crash.
