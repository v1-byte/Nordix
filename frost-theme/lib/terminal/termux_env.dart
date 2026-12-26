import '../core/native_bridge.dart';
import 'linux_env.dart' show LaunchSpec;

/// Lingkungan Termux (tab kedua) di dalam aplikasi ini.
///
/// Bootstrap Termux resmi dijalankan lewat proot dengan prefix di-bind ke
/// path aslinya (/data/data/com.termux/files/usr), karena shebang, RUNPATH,
/// dan repo `pkg` semuanya absolut ke path itu. Berbeda dengan tab Alpine,
/// di sini TIDAK ada `-0` (root semu): `pkg` menolak jalan sebagai root.
/// uid di tab ini adalah uid aplikasi apa adanya.
class TermuxEnv {
  static const guestPrefix = '/data/data/com.termux/files/usr';
  static const guestHome = '/data/data/com.termux/files/home';
  static const guestCache = '/data/data/com.termux/cache';

  /// Argumen proot untuk shell interaktif Termux. Dipisah dari [build] agar
  /// bisa dites tanpa saluran native. Urutan bind penting: skeleton rootfs
  /// kosong menyediakan folder tujuan bind.
  static List<String> shellArgs(Map<String, String> p) {
    final args = <String>[
        // TANPA -0: pkg harus jalan sebagai user biasa (uid aplikasi).
        '--link2symlink',
        '-r', p['rootfs']!,
        '-b', '${p['prefix']!}:$guestPrefix',
        '-b', '${p['home']!}:$guestHome',
        '-b', '${p['cache']!}:$guestCache',
        '-b', '/dev',
        '-b', '/proc',
        '-b', '/sys',
        '-w', guestHome,
        '/usr/bin/env', '-i',
        'HOME=$guestHome',
        'PREFIX=$guestPrefix',
        'TERMUX_PREFIX=$guestPrefix',
        'TMPDIR=$guestPrefix/tmp',
        'TERM=xterm-256color',
        'COLORTERM=truecolor',
        'LANG=en_US.UTF-8',
        'PATH=$guestPrefix/bin:$guestPrefix/bin/applets',
        'SHELL=$guestPrefix/bin/bash',
        'LD_LIBRARY_PATH=$guestPrefix/lib',
        // termux-exec: intercept execve agar biner dari folder data bisa
        // jalan di Android 10+ (W^X) lewat loader proot.
        'LD_PRELOAD=$guestPrefix/lib/libtermux-exec-ld-preload.so',
        '$guestPrefix/bin/bash', '-l',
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
    final p = await NativeBridge.termuxPaths();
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
