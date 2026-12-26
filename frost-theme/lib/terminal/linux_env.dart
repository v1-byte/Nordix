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
  static List<String> shellArgs(Map<String, String> p) => [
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
