import 'dart:async';
import 'dart:io';

import '../core/terminal_engine.dart';

/// Target pemindaian: perangkat ini sendiri (loopback). Di Android, layanan di
/// dalam proot (SSH/VNC/HTTP) terlihat di sini karena proot berbagi jaringan.
const kScanHost = '127.0.0.1';

/// Uji satu port TCP: terbuka bila sambungan berhasil dalam [timeout].
Future<bool> probePort(String host, int port,
    {Duration timeout = const Duration(milliseconds: 400)}) async {
  try {
    final s = await Socket.connect(host, port, timeout: timeout);
    s.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// Pemindaian nyata untuk perintah `scan`: tiap port di [scanPorts] diuji
/// paralel. Bila gagal total (mis. platform tanpa soket), kembali ke daftar
/// statis agar perintah tetap berjalan.
Future<List<ScanPort>> realScan({String host = kScanHost}) async {
  try {
    return await Future.wait([
      for (final p in scanPorts)
        probePort(host, int.parse(p.port.split('/').first))
            .then((open) => ScanPort(p.port, p.service, open)),
    ]);
  } catch (_) {
    return scanPorts;
  }
}
