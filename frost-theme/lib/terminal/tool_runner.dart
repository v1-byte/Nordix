import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/native_bridge.dart';
import 'linux_env.dart';

/// Tombol sekali klik. Perintahnya tetap (bawaan BusyBox Alpine), tanpa masukan bebas.
const linuxTools = <String, String>{
  'web': 'wget -S --spider -T 10 https://google.com',
  'dns': 'nslookup google.com',
  'disk': 'df -h',
  'mem': 'free -m',
  'ping': 'ping -c 4 -W 3 1.1.1.1',
  'port': 'netstat -tuln',
  'top': 'top -b -n 1 | head -n 20',
  'uptime': 'uptime',
};

/// Argumen proot shell interaktif, dengan `-l` diganti satu perintah.
List<String> toolArgs(Map<String, String> paths, String command) {
  final a = LinuxEnv.shellArgs(paths);
  return ['--kill-on-exit', ...a.sublist(0, a.length - 1), '-c', command];
}

class ToolRun {
  Process? _p;
  bool _stopped = false;

  void stop() {
    _stopped = true;
    _p?.kill(ProcessSignal.sigkill);
  }

  /// Mengalirkan output per baris. Mengembalikan kode keluar, atau null bila
  /// dihentikan atau melewati batas waktu. Melempar bila shell tidak bisa dimulai.
  Future<int?> start(String command, void Function(String) onLine,
      {Duration limit = const Duration(seconds: 15)}) async {
    final paths = await NativeBridge.linuxPaths();
    // bin/sh di Alpine adalah symlink absolut, jadi tautannya jangan diikuti.
    if (FileSystemEntity.typeSync('${paths['rootfs']}/bin/sh', followLinks: false) ==
        FileSystemEntityType.notFound) {
      throw StateError('rootfs belum terpasang, jalankan install-rootfs');
    }
    final p = await Process.start(paths['proot']!, toolArgs(paths, command), environment: {
      'PROOT_LOADER': paths['loader']!,
      'PROOT_TMP_DIR': paths['tmp']!,
    });
    _p = p;
    if (_stopped) p.kill(ProcessSignal.sigkill);
    Future<void> pipe(Stream<List<int>> s) => s
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach(onLine);
    final done = Future.wait([pipe(p.stdout), pipe(p.stderr)]);
    var timedOut = false;
    final timer = Timer(limit, () {
      timedOut = true;
      p.kill(ProcessSignal.sigkill);
    });
    try {
      final code = await p.exitCode;
      await done.timeout(const Duration(seconds: 2), onTimeout: () => const []);
      return _stopped || timedOut ? null : code;
    } finally {
      timer.cancel();
    }
  }
}
