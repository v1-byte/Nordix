import '../core/native_bridge.dart';

class LaunchSpec {
  LaunchSpec(this.exe, this.args, this.env);
  final String exe;
  final List<String> args;
  final Map<String, String> env;
}

/// Menyusun perintah proot untuk masuk ke rootfs Linux.
class LinuxEnv {
  /// Argumen proot untuk shell interaktif. Dipisah dari [build] agar bisa dites tanpa saluran native.
  static List<String> shellArgs(Map<String, String> p) {
    final args = <String>[
        '-0', // fake root
        '--link2symlink',
        '-r', p['rootfs']!,
        '-b', '/dev',
        '-b', '/proc',
        '-b', '/sys',
        // jembatan perintah `forge` (lihat forge_bridge.dart)
        '-b', '${p['tmp']!}/forge-bridge:/forge-bridge',
        '-w', '/root',
        '/usr/bin/env', '-i',
        'HOME=/root',
        'USER=root',
        'LOGNAME=root',
        'SHELL=/bin/sh',
        'TMPDIR=/tmp',
        'TERM=xterm-256color',
        'COLORTERM=truecolor',
        'LANG=C.UTF-8',
        'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
        '/bin/sh', '-l',
      ];
    // Jembatan Termux:API (shim shell <-> aplikasi) di /frost-api.
    final api = p['apiBridge'] ?? '';
    if (api.isNotEmpty) args.addAll(['-b', '$api:/frost-api']);
    // Penyimpanan HP bersama di /sdcard — hanya bila pengguna mengizinkan
    // (native mengosongkan sdcardHost bila toggle mati).
    final sdHost = p['sdcardHost'] ?? '';
    final sdGuest = p['sdcardGuest'] ?? '';
    if (sdHost.isNotEmpty && sdGuest.isNotEmpty) {
      args.addAll(['-b', '$sdHost:$sdGuest']);
    }
    return args;
  }

  static Future<LaunchSpec> build() async {
    final p = await NativeBridge.linuxPaths();
    return LaunchSpec(
      p['proot']!,
      shellArgs(p),
      {
        'PROOT_LOADER': p['loader']!,
        'PROOT_TMP_DIR': p['tmp']!,
      },
    );
  }
}
