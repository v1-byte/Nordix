import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Jembatan Flutter <-> Kotlin. Semua fitur tingkat sistem lewat sini.
class NativeBridge {
  static const _ch = MethodChannel('tech.frostbyte.frosttheme/system');

  /// Teks galat yang enak dibaca: pesan dari Kotlin tanpa pembungkus PlatformException.
  static String errText(Object e) {
    if (e is PlatformException) {
      final m = e.message;
      if (m != null && m.trim().isNotEmpty) return m.trim();
      return e.code;
    }
    return '$e';
  }

  /// {available: bool, granted: bool}
  static Future<Map<String, dynamic>> shizukuStatus() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('shizukuStatus'));

  static Future<void> shizukuRequest() => _ch.invokeMethod('shizukuRequest');

  /// Warna Material You seluruh sistem (lihat docs/TEMA-SISTEM.md).
  static Future<bool> temaSistem(int warna) async =>
      await _ch.invokeMethod('temaSistem', {'warna': warna}) as bool;

  static Future<bool> kembalikanSistem() async =>
      await _ch.invokeMethod('kembalikanSistem') as bool;

  /// 'aktif', 'belum', atau 'tidak_didukung'.
  static Future<String> statusSistem() async =>
      await _ch.invokeMethod('statusSistem') as String;

  /// 'ok', 'izin_notifikasi', 'pengembang_mati', atau 'tidak_didukung'.
  static Future<String> mulaiAktivasi(int warna) async =>
      await _ch.invokeMethod('mulaiAktivasi', {'warna': warna}) as String;

  /// {operator, cells: [...], wifi: [...], cellError}
  static Future<Map<String, dynamic>> sinyalScan() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('sinyalScan'));

  /// Nyalakan/matikan kompas; false bila HP tidak punya sensornya.
  static Future<bool> sinyalKompas(bool on) async =>
      await _ch.invokeMethod('sinyalKompas', {'on': on}) as bool;

  /// {heading, dbm}
  static Future<Map<String, dynamic>> sinyalSample({required bool wifi, double? lat, double? lon}) async =>
      Map<String, dynamic>.from(
          await _ch.invokeMethod('sinyalSample', {'wifi': wifi, 'lat': lat, 'lon': lon}));

  /// Mengembalikan lokasi berkas yang ditulis.
  static Future<String> simpanUnduhan(String nama, String mime, String isi) async =>
      await _ch.invokeMethod('simpanUnduhan', {'nama': nama, 'mime': mime, 'isi': isi}) as String;

  /// entries: [{resource, type, value}] -> dibuat jadi fabricated overlay.
  static Future<String> applyOverlay(String name, List<Map<String, dynamic>> entries) async =>
      await _ch.invokeMethod('applyOverlay', {'name': name, 'entries': entries}) as String;

  /// Mematikan semua overlay buatan app. Mengembalikan ringkasan.
  static Future<String> clearOverlays() async =>
      await _ch.invokeMethod('clearOverlays') as String;

  /// Diagnosis fabricated overlay di perangkat ini (menulis, mengaktifkan, membaca, lalu
  /// membersihkan overlay uji). Mengembalikan laporan teks.
  static Future<String> overlayProbe() async =>
      await _ch.invokeMethod('overlayProbe') as String;

  /// {proot, loader, rootfs, tmp}
  static Future<Map<String, String>> linuxPaths() async =>
      Map<String, String>.from(await _ch.invokeMethod('linuxPaths'));

  static Future<bool> isRootfsInstalled({String distro = 'alpine'}) async =>
      await _ch.invokeMethod('isRootfsInstalled', {'distro': distro}) as bool;

  static Future<String> installRootfs({String distro = 'alpine'}) async =>
      await _ch.invokeMethod('installRootfs', {'distro': distro}) as String;

  /// Hapus rootfs (default alpine).
  static Future<String> wipeRootfs({String distro = 'alpine'}) async =>
      await _ch.invokeMethod('wipeRootfs', {'distro': distro}) as String;

  // --- Termux (tab kedua, bootstrap resmi via proot bind) ---

  /// {proot, loader, prefix, home, cache, rootfs, tmp, guestPrefix, guestHome, guestCache}
  static Future<Map<String, String>> termuxPaths() async =>
      Map<String, String>.from(await _ch.invokeMethod('termuxPaths'));

  static Future<bool> isTermuxInstalled() async =>
      await _ch.invokeMethod('isTermuxInstalled') as bool;

  static Future<String> installTermux() async =>
      await _ch.invokeMethod('installTermux') as String;

  /// Hapus seluruh lingkungan Termux.
  static Future<String> wipeTermux() async =>
      await _ch.invokeMethod('wipeTermux') as String;

  // --- Distro Linux aktif (Alpine/Ubuntu/Debian) ---

  /// Kunci distro aktif: 'alpine', 'ubuntu', atau 'debian'.
  static Future<String> linuxDistro() async =>
      await _ch.invokeMethod('linuxDistro') as String;

  /// Pilih distro aktif dan simpan (tidak memasang apa pun).
  static Future<String> setLinuxDistro(String distro) async =>
      await _ch.invokeMethod('setLinuxDistro', {'distro': distro}) as String;

  /// Semua distro yang dikenal: {kunci: nama tampil}.
  static Future<Map<String, String>> linuxDistros() async =>
      Map<String, String>.from(await _ch.invokeMethod('linuxDistros'));

  // --- Sesi latar: foreground service + wakelock + mulai otomatis ---

  /// Mulai foreground service agar shell tetap hidup di latar.
  static Future<void> terminalServiceStart() =>
      _ch.invokeMethod('terminalServiceStart');

  /// Berhentikan foreground service sesi terminal.
  static Future<void> terminalServiceStop() =>
      _ch.invokeMethod('terminalServiceStop');

  /// Nyalakan/matikan wakelock (service harus sudah jalan).
  static Future<void> terminalWakeLock(bool on) =>
      _ch.invokeMethod('terminalWakeLock', {'on': on});

  /// true bila "Mulai otomatis" (Termux:Boot) aktif.
  static Future<bool> bootAutostart() async =>
      await _ch.invokeMethod('bootAutostart') as bool;

  static Future<void> setBootAutostart(bool on) =>
      _ch.invokeMethod('setBootAutostart', {'on': on});

  // --- Akses penyimpanan HP (/sdcard) ---

  /// {enabled: bool, fullAccess: bool}
  static Future<Map<String, dynamic>> storageStatus() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('storageStatus'));

  /// Aktif/nonaktifkan bind /sdcard. Mengembalikan status terbaru.
  /// Bila diaktifkan tanpa izin penuh, layar Pengaturan dibuka sekali.
  static Future<Map<String, dynamic>> setStorageEnabled(bool on) async =>
      Map<String, dynamic>.from(
          await _ch.invokeMethod('setStorageEnabled', {'on': on}));

  /// Buka layar "Akses semua file" di Pengaturan Android.
  static Future<void> requestStorageFullAccess() =>
      _ch.invokeMethod('requestStorageFullAccess');

  // --- Termux:API (clipboard/notifikasi/baterai dari UI) ---

  static Future<String> apiClipboardGet() async =>
      await _ch.invokeMethod('apiClipboardGet') as String;

  static Future<String> apiClipboardSet(String text) async =>
      await _ch.invokeMethod('apiClipboardSet', {'text': text}) as String;

  static Future<String> apiNotify(String title, String content) async =>
      await _ch.invokeMethod('apiNotify', {'title': title, 'content': content})
          as String;

  static Future<Map<String, dynamic>> apiBatteryStatus() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('apiBatteryStatus'));

  static Future<String> apiToast(String text) async =>
      await _ch.invokeMethod('apiToast', {'text': text}) as String;

  static Future<String> apiVibrate(int ms) async =>
      await _ch.invokeMethod('apiVibrate', {'ms': ms}) as String;

  static Future<Map<String, dynamic>> apiDeviceInfo() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('apiDeviceInfo'));

  // --- Intent dari widget & tombol Berhenti notifikasi ---

  /// 'termux'/'alpine' bila halaman dibuka dari widget, selain itu null.
  static Future<String?> consumeWidgetEnv() async =>
      await _ch.invokeMethod('consumeWidgetEnv') as String?;

  /// true sekali bila tombol "Berhenti" di notifikasi FGS baru ditekan.
  static Future<bool> consumeSessionsStop() async =>
      await _ch.invokeMethod('consumeSessionsStop') as bool;

  // --- Engine Nordix integration ---

  /// Status mesin: {prootOk, rootfsInstalled, vnc, ssh, bridgeFiles, distro, rootfsPath}
  static Future<Map<String, dynamic>> engineStatus() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('engineStatus'));

  /// Jalankan ensure-vnc.sh di dalam rootfs (butuh rootfs terpasang).
  /// [password] opsional — dikirim sebagai env VNC_PASS agar sinkron dengan app.
  static Future<String> ensureVnc({String? password}) async =>
      await _ch.invokeMethod('ensureVnc', {
        if (password != null && password.isNotEmpty) 'password': password,
      }) as String;

  /// Jalankan start-desktop.sh (VNC + XFCE bila tersedia).
  /// [password] opsional — dikirim sebagai env VNC_PASS.
  static Future<String> startDesktop({String? password}) async =>
      await _ch.invokeMethod('startDesktop', {
        if (password != null && password.isNotEmpty) 'password': password,
      }) as String;

  /// Memasang XFCE + TigerVNC di rootfs. Bisa beberapa menit.
  static Future<String> setupDesktop() async =>
      await _ch.invokeMethod('setupDesktop') as String;

  /// Jalankan ensure-sshd.sh.
  static Future<String> ensureSsh() async =>
      await _ch.invokeMethod('ensureSsh') as String;

  /// {battery, charging, ram, storage, netBytes, cpuTotal, cpuIdle}; kunci bisa tidak ada.
  static Future<Map<String, dynamic>> systemStats() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('systemStats'));

  /// {model, android, kernel, version, online}
  static Future<Map<String, dynamic>> deviceInfo() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('deviceInfo'));

  /// [{package, label, icon(PNG)}] semua aplikasi yang punya ikon peluncur.
  static Future<List<Map<String, dynamic>>> listApps() async {
    final r = await _ch.invokeMethod('listApps') as List;
    return [for (final e in r) Map<String, dynamic>.from(e as Map)];
  }

  static Future<bool> launchApp(String package) async =>
      await _ch.invokeMethod('launchApp', {'package': package}) as bool;

  /// Membuka aplikasi musik bawaan. false bila tidak ada.
  static Future<bool> openMusicApp() async => await _ch.invokeMethod('openMusicApp') as bool;

  /// Membuka halaman utama Pengaturan Android.
  static Future<bool> openSystemSettings() async => await _ch.invokeMethod('openSystemSettings') as bool;

  /// Membuka halaman info aplikasi di Pengaturan Android.
  static Future<void> openAppSettings(String package) =>
      _ch.invokeMethod('openAppSettings', {'package': package});

  /// Paket bawaan untuk telepon, peramban, pesan, kamera.
  static Future<List<String>> defaultApps() async =>
      List<String>.from(await _ch.invokeMethod('defaultApps') as List);

  /// true bila wallpaper hidup Nordix sedang terpasang.
  static Future<bool> liveWallpaper(int style, int bg, int accent, int ink) async =>
      await _ch.invokeMethod('liveWallpaper', {'style': style, 'bg': bg, 'accent': accent, 'ink': ink}) as bool;

  /// Jawaban tantangan sandi VNC (DES), dihitung di sisi Android.
  static Future<Uint8List> vncAuth(String password, Uint8List challenge) async =>
      await _ch.invokeMethod('vncAuth', {'password': password, 'challenge': challenge}) as Uint8List;

  static Future<void> pickLiveWallpaper() => _ch.invokeMethod('pickLiveWallpaper');

  static Future<void> stopLiveWallpaper() => _ch.invokeMethod('stopLiveWallpaper');

  static Future<void> setWallpaper(Uint8List png) => _ch.invokeMethod('setWallpaper', {'png': png});

  static Future<bool> setNightMode(bool dark) async =>
      await _ch.invokeMethod('setNightMode', {'dark': dark}) as bool;

  /// Menutup aplikasi. false bila Frost masih launcher bawaan (tidak ditutup).
  static Future<bool> exitLauncher() async => await _ch.invokeMethod('exitLauncher') as bool;

  /// true sekali bila tombol "Frost Menu" di panel baru saja ditekan.
  static Future<bool> consumeMenuRequest() async => await _ch.invokeMethod('consumeMenuRequest') as bool;

  /// Meminta sistem menambahkan tombol ke panel. false = tambahkan manual.
  static Future<bool> isDefaultHome() async => await _ch.invokeMethod('isDefaultHome') as bool;

  static Future<bool> consumeHomeRequest() async => await _ch.invokeMethod('consumeHomeRequest') as bool;

  static Future<bool> addTile() async => await _ch.invokeMethod('addTile') as bool;

  static Future<bool> torchStatus() async => await _ch.invokeMethod('torchStatus') as bool;

  /// false bila HP tidak punya lampu kilat.
  static Future<bool> setTorch(bool on) async => await _ch.invokeMethod('setTorch', {'on': on}) as bool;

  /// Membuka pengaturan "Aplikasi beranda bawaan".
  static Future<void> openHomeSettings() => _ch.invokeMethod('openHomeSettings');
}
