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

  /// true sekali bila tombol "Nordix Menu" di panel baru saja ditekan.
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
