// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xterm/xterm.dart';

import '../core/native_bridge.dart';
import '../secops/core/palette.dart';
import '../secops/data/frost_data_source.dart';
import '../secops/data/models.dart';
import '../secops/state/ui_state.dart';
import '../settings/settings_page.dart';
import 'desktop_panel.dart';
import 'engine_status.dart';
import 'forge_bridge.dart';
import 'key_input.dart';
import 'linux_env.dart';
import 'matrix_fx.dart';
import 'neon_widgets.dart';
import 'termux_env.dart';

/// Tema terminal bergaya FORGE SEC-OPS (warna dari `P` di secops/core/palette.dart).
/// Getter, bukan const, agar mengikuti tema aktif.
TerminalTheme get _geTheme => TerminalTheme(
  cursor: P.orange,
  selection: P.cyan.withOpacity(.4),
  foreground: P.ink,
  background: Color.lerp(P.bg, Colors.black, .4)!,
  black: P.bg,
  red: P.red,
  green: P.green,
  yellow: P.orange,
  blue: P.cyan,
  magenta: P.tone(const Color(0xFFB48CFF)),
  cyan: P.cyan,
  white: P.ink,
  brightBlack: P.dim,
  brightRed: P.red,
  brightGreen: P.green,
  brightYellow: P.orange,
  brightBlue: P.cyan,
  brightMagenta: P.tone(const Color(0xFFB48CFF)),
  brightCyan: P.cyan,
  brightWhite: Colors.white,
  searchHitBackground: P.orange,
  searchHitBackgroundCurrent: P.green,
  searchHitForeground: P.bg,
);

/// Satu sesi shell: terminal + proses proot-nya. Terminal dipertahankan saat dimulai ulang.
class _Session {
  _Session(this.id, this.env) : terminal = Terminal(maxLines: 10000);
  final int id;
  final ShellEnvKind env;
  String? name; // nama kustom tab; null = "sh <id>"
  String get title => name ?? 'sh $id';
  final Terminal terminal;
  final TerminalController controller = TerminalController();
  Pty? pty;
  int? exitCode; // null = berjalan (atau belum dimulai)
  bool get alive => pty != null && exitCode == null;
}

/// Lingkungan shell yang bisa dipilih per tab: Termux (pkg/apt) atau Linux
/// Alpine via proot (apk). Keduanya jalan di dalam satu APK ini.
enum ShellEnvKind { termux, alpine }

/// Shell dengan banyak sesi, baris tombol khusus papan ketik layar,
/// salin/tempel, ukuran font, dan mulai ulang setelah shell berhenti.
/// Lingkungan aktif (Termux/Alpine) dipilih lewat pemilih di bilah judul;
/// sesi tiap lingkungan dipertahankan terpisah.
class TerminalPage extends StatefulWidget {
  const TerminalPage({super.key, this.initialCommand});

  /// Dijalankan sekali di sesi pertama, begitu shell siap.
  final String? initialCommand;

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

/// Spanduk pembuka tiap sesi (warna ANSI).
String _bannerFor(ShellEnvKind env, [String distroName = 'Alpine Linux 3.20']) => env == ShellEnvKind.termux
    ? '\x1b[1;36mNORDIX\x1b[0m\x1b[2m  ·  Termux (pkg) di dalam Frost Theme\x1b[0m\r\n'
        '\x1b[2mJalankan \x1b[0;36mpkg update && pkg install python\x1b[0;2m untuk mulai. Tekan lama untuk menu.\x1b[0m\r\n\r\n'
    : '\x1b[1;36mNORDIX\x1b[0;1m AEGIS\x1b[0m\x1b[2m  ·  $distroName (proot)\x1b[0m\r\n'
        '\x1b[2mKetik \x1b[0;36mforge help\x1b[0;2m untuk perintah AEGIS. Tekan lama untuk menu.\x1b[0m\r\n\r\n';

/// Label singkat lingkungan untuk bilah status.
String _envLabel(ShellEnvKind env, [String distroName = 'Alpine']) =>
    env == ShellEnvKind.termux ? 'Termux · pkg' : '$distroName · proot';

/// Perintah per kategori: (nama, perintah).
const _commandsAlpine = <String, List<(String, String)>>{
  'Berkas': [
    ('Daftar isi', 'ls -la'),
    ('Folder sekarang', 'pwd'),
    ('Naik satu folder', 'cd ..'),
    ('Ke beranda', 'cd ~'),
    ('Ukuran isi folder', 'du -sh *'),
  ],
  'Sistem': [
    ('Info sistem', 'uname -a'),
    ('Ruang disk', 'df -h'),
    ('Memori', 'free -m'),
    ('Proses', 'ps'),
    ('Lama menyala', 'uptime'),
    ('Bersihkan layar', 'clear'),
  ],
  'Jaringan': [
    ('Alamat IP', 'ip addr'),
    ('Tes koneksi', 'ping -c 4 1.1.1.1'),
    ('Server DNS', 'cat /etc/resolv.conf'),
  ],
  'Paket': [
    ('Siapkan terminal', 'nordix-setup'),
    ('Alat pengembang (Node, C)', 'nordix-setup dev'),
    ('Perbarui daftar', 'apk update'),
    ('Paket terpasang', 'apk info'),
  ],
  'AEGIS': [
    ('Bantuan forge', 'forge help'),
  ],
};

/// Perintah pintas tab Termux (pkg/apt).
const _commandsTermux = <String, List<(String, String)>>{
  'Berkas': [
    ('Daftar isi', 'ls -la'),
    ('Folder sekarang', 'pwd'),
    ('Naik satu folder', 'cd ..'),
    ('Ke beranda', 'cd ~'),
    ('Ukuran isi folder', 'du -sh *'),
  ],
  'Sistem': [
    ('Info sistem', 'uname -a'),
    ('Ruang disk', 'df -h'),
    ('Memori', 'free -m'),
    ('Proses', 'ps'),
    ('Lama menyala', 'uptime'),
    ('Bersihkan layar', 'clear'),
  ],
  'Jaringan': [
    ('Alamat IP', 'ip addr'),
    ('Tes koneksi', 'ping -c 4 1.1.1.1'),
    ('Server DNS', 'cat /etc/resolv.conf'),
  ],
  'Paket': [
    ('Perbarui daftar (pkg)', 'pkg update'),
    ('Pasang Python', 'pkg install python'),
    ('Pasang alat dasar', 'pkg install git curl wget nano vim'),
    ('Paket terpasang', 'pkg list-installed'),
    ('Bersihkan cache', 'pkg clean'),
  ],
  'Python': [
    ('Versi Python', 'python -V'),
    ('REPL Python', 'python'),
    ('Versi pip', 'pip --version'),
  ],
};

Map<String, List<(String, String)>> _commandsFor(ShellEnvKind env) =>
    env == ShellEnvKind.termux ? _commandsTermux : _commandsAlpine;

class _TerminalPageState extends State<TerminalPage> with AutomaticKeepAliveClientMixin {
  static const _maxSessions = 4;
  static const _fontKey = 'terminal.fontSize';
  static const _envKey = 'terminal.envKind';

  // Satu terminal sistem: sesi hidup selama aplikasi berjalan, bukan selama halamannya.
  // Sesi dipisah per lingkungan agar tab Termux dan Alpine tidak tercampur.
  static final Map<ShellEnvKind, List<_Session>> _sessionsByEnv = {
    ShellEnvKind.termux: [],
    ShellEnvKind.alpine: [],
  };
  static final Map<ShellEnvKind, int> _activeByEnv = {
    ShellEnvKind.termux: 0,
    ShellEnvKind.alpine: 0,
  };
  // Default tetap Alpine (perilaku lama); Termux dipilih lewat pemilih tab.
  // Konsekuensinya Termux tidak diunduh diam-diam saat terminal pertama dibuka.
  static ShellEnvKind _env = ShellEnvKind.alpine;
  static int _nextId = 1;
  static ForgeBridge? _forge;
  static _TerminalPageState? _live; // tampilan yang sedang memakai sesi
  bool? _installed; // Alpine
  bool? _termuxInstalled;
  bool _installing = false;
  bool _termuxInstalling = false;
  late String? _pending = widget.initialCommand;
  String _status = '';
  String _termuxStatus = '';
  String? _fatal; // pesan yang menghalangi shell mulai (mis. proot tidak ada)
  bool _ctrl = false;
  bool _alt = false;
  bool _moreKeys = false;
  bool _autoInstalled = false;
  bool _autoTermuxInstalled = false;
  bool _desktop = false; // panel Desktop/VNC di atas shell
  double _fontSize = 12.5;
  bool _fx = false; // efek latar opsional; nyalakan lewat tombol ⚡ atau menu
  // Distro Linux aktif (alpine/ubuntu/debian) dan nama tampilnya.
  String _distro = 'alpine';
  String _distroName = 'Alpine Linux 3.20';
  // Akses /sdcard dan sesi latar.
  bool _storageEnabled = false;
  bool _storageFull = false;
  bool _wakeLock = false;
  bool _autostart = false;
  bool _svcOn = false; // foreground service sedang diminta jalan
  Timer? _intentTimer; // polling intent widget / tombol Berhenti notifikasi
  // Cubit dua jari: posisi tiap jari, jarak awal, dan ukuran huruf awal.
  final Map<int, Offset> _fingers = {};
  double? _pinchDist;
  double? _pinchFont = 12.5;
  // Tekan lama (tanpa geser) = klik kanan.
  Offset? _holdAt;
  Duration _holdStart = Duration.zero;
  final Stream<int> _tick = Stream<int>.periodic(const Duration(seconds: 1), (i) => i).asBroadcastStream();

  List<_Session> get _sessions => _sessionsByEnv[_env]!;
  int get _active => _activeByEnv[_env]!;
  set _active(int v) => _activeByEnv[_env] = v;

  _Session? get _cur {
    final list = _sessions;
    if (list.isEmpty) return null;
    return list[_active.clamp(0, list.length - 1)];
  }

  bool get _envReady =>
      _env == ShellEnvKind.termux ? (_termuxInstalled ?? false) : (_installed ?? false);
  bool get _envInstalling =>
      _env == ShellEnvKind.termux ? _termuxInstalling : _installing;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _live = this;
    _loadFont();
    _loadEnv();
    _check();
    _checkTermux();
    _loadExtras();
    _startIntentPolling();
  }

  /// Muat status distro, /sdcard, wakelock, dan autostart dari native.
  Future<void> _loadExtras() async {
    try {
      final d = await NativeBridge.linuxDistro();
      final names = await NativeBridge.linuxDistros();
      final st = await NativeBridge.storageStatus();
      final boot = await NativeBridge.bootAutostart();
      if (!mounted) return;
      setState(() {
        _distro = d;
        _distroName = names[d] ?? d;
        _storageEnabled = st['enabled'] == true;
        _storageFull = st['fullAccess'] == true;
        _autostart = boot;
      });
    } catch (_) {
      /* native belum siap: pakai nilai bawaan */
    }
  }

  /// Polling intent dari widget dan tombol "Berhenti" notifikasi FGS.
  /// Native menyimpan flag-nya; di sini dibaca tiap 2 detik selagi halaman hidup.
  void _startIntentPolling() {
    _intentTimer?.cancel();
    _intentTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final stop = await NativeBridge.consumeSessionsStop();
        if (stop) {
          _killAllSessions();
          return;
        }
        final env = await NativeBridge.consumeWidgetEnv();
        if (env != null && mounted) {
          await _setEnv(env == 'termux' ? ShellEnvKind.termux : ShellEnvKind.alpine);
        }
      } catch (_) {
        /* abaikan: polling berikutnya mencoba lagi */
      }
    });
  }

  /// Matikan semua sesi shell (dari tombol "Berhenti" di notifikasi).
  void _killAllSessions() {
    for (final list in _sessionsByEnv.values) {
      for (final s in list) {
        s.pty?.kill();
        s.exitCode = -1;
      }
    }
    _syncShellFlag();
    if (mounted) setState(() {});
    _toast('Sesi terminal dihentikan dari notifikasi');
  }

  /// Nyalakan/matikan foreground service sesi latar.
  Future<void> _setSvc(bool on) async {
    setState(() => _svcOn = on);
    try {
      if (on) {
        await NativeBridge.terminalServiceStart();
        if (_wakeLock) await NativeBridge.terminalWakeLock(true);
      } else {
        await NativeBridge.terminalServiceStop();
      }
    } catch (e) {
      if (mounted) _toast('Sesi latar: ${NativeBridge.errText(e)}');
    }
  }

  /// Pilih distro Linux aktif; rootfs distro itu dicek/diunduh seperti Alpine.
  Future<void> _setDistro(String key, String name) async {
    try {
      await NativeBridge.setLinuxDistro(key);
    } catch (e) {
      if (mounted) _toast('Gagal memilih distro: ${NativeBridge.errText(e)}');
      return;
    }
    if (!mounted) return;
    setState(() {
      _distro = key;
      _distroName = name;
      _installed = null;
      _autoInstalled = false;
    });
    await _check();
  }

  /// Aktif/nonaktifkan bind /sdcard. Sesi yang sudah jalan tidak berubah;
  /// sesi baru (tab baru / mulai ulang) yang memakai pengaturan ini.
  Future<void> _setStorage(bool on) async {
    try {
      final st = await NativeBridge.setStorageEnabled(on);
      if (!mounted) return;
      setState(() {
        _storageEnabled = st['enabled'] == true;
        _storageFull = st['fullAccess'] == true;
      });
      _toast(on
          ? (_storageFull
              ? 'Akses /sdcard aktif (seluruh penyimpanan). Berlaku untuk sesi baru.'
              : 'Folder app di /sdcard aktif. Untuk seluruh HP, izinkan "Akses semua file" di Pengaturan.')
          : 'Akses /sdcard nonaktif untuk sesi baru.');
    } catch (e) {
      if (mounted) _toast('Penyimpanan: ${NativeBridge.errText(e)}');
    }
  }

  Future<void> _loadEnv() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_envKey);
      if (!mounted || v == null) return;
      final kind = v == 'termux' ? ShellEnvKind.termux : ShellEnvKind.alpine;
      if (kind == _env) return;
      setState(() => _env = kind);
      // Lingkungan tersimpan mungkin berbeda dari default saat initState
      // sudah berjalan; pastikan pemeriksaannya kini berjalan untuk tab aktif.
      if (kind == ShellEnvKind.termux) {
        await _checkTermux();
      } else {
        await _check();
      }
    } catch (_) {
      /* tanpa penyimpanan: pakai bawaan (alpine) */
    }
  }

  Future<void> _setEnv(ShellEnvKind kind) async {
    if (kind == _env) return;
    setState(() {
      _env = kind;
      _fatal = null;
    });
    try {
      (await SharedPreferences.getInstance()).setString(_envKey, kind.name);
    } catch (_) {}
    // Pastikan lingkungan tujuan sudah terpasang / sesi pertamanya dibuat.
    if (kind == ShellEnvKind.termux) {
      await _checkTermux();
    } else {
      await _check();
    }
  }

  Future<void> _loadFont() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getDouble(_fontKey);
      if (v != null && v >= 8 && v <= 24 && mounted) setState(() => _fontSize = v);
    } catch (_) {
      /* tanpa penyimpanan: pakai bawaan */
    }
  }

  Future<void> _setFont(double v) async {
    final n = v.clamp(8.0, 24.0).toDouble();
    setState(() => _fontSize = n);
    try {
      (await SharedPreferences.getInstance()).setDouble(_fontKey, n);
    } catch (_) {}
  }

  void _toggleDesktop() => setState(() => _desktop = !_desktop);

  double get _spread {
    final p = _fingers.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _pinchDown(PointerDownEvent e) {
    if (e.buttons & kSecondaryButton != 0) {
      _holdAt = null;
      _menu(e.position); // klik kanan tetikus
      return;
    }
    _holdAt = _fingers.isEmpty ? e.position : null;
    _holdStart = e.timeStamp;
    _fingers[e.pointer] = e.position;
    if (_fingers.length == 2) {
      _pinchDist = _spread;
      _pinchFont = _fontSize;
    }
  }

  void _pinchMove(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.position;
    // geser = gulir atau pilih teks, bukan tekan lama
    final h = _holdAt;
    if (h != null && (e.position - h).distance > 16) _holdAt = null;
    final d = _pinchDist;
    final pf = _pinchFont;
    if (_fingers.length != 2 || d == null || d <= 0 || pf == null) return;
    // dibulatkan per 0,5 agar terminal tidak diukur ulang di setiap gerakan
    final n = ((pf * _spread / d * 2).round() / 2).clamp(8.0, 24.0).toDouble();
    if (n != _fontSize) setState(() => _fontSize = n);
  }

  void _pinchEnd(PointerEvent e) {
    final h = _holdAt;
    _holdAt = null;
    // menu muncul saat jari diangkat, jadi tekan-lama-lalu-seret tetap memilih teks
    if (h != null && e is PointerUpEvent && e.timeStamp - _holdStart >= const Duration(milliseconds: 500)) {
      _menu(h);
    }
    _fingers.remove(e.pointer);
    if (_fingers.length < 2 && _pinchDist != null) {
      _pinchDist = null;
      _setFont(_fontSize); // simpan ukuran terakhir
    }
  }

  /// Menu konteks ala komputer untuk sesi aktif, muncul di titik [at].
  Future<void> _menu(Offset at) async {
    final s = _cur;
    if (s == null) return;
    PopupMenuItem<VoidCallback> item(IconData icon, String label, VoidCallback? run, [Color? c]) {
      final color = run == null ? P.faint : (c ?? P.ink);
      return PopupMenuItem<VoidCallback>(
        value: run,
        enabled: run != null,
        height: 40,
        child: Row(children: [
          Icon(icon, size: 16, color: run == null ? P.faint : (c ?? P.cyan)),
          const SizedBox(width: 10),
          Text(label, style: mono(11.5, color: color)),
        ]),
      );
    }

    final area = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = area.globalToLocal(at);
    final run = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(p & Size.zero, Offset.zero & area.size),
      color: P.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: P.cyan.withOpacity(.7)),
      ),
      items: [
        item(Icons.copy, 'Salin', s.controller.selection == null ? null : () => _copy()),
        item(Icons.paste, 'Tempel', s.alive ? () => _paste() : null),
        const PopupMenuDivider(),
        item(Icons.cleaning_services, 'Bersihkan layar', s.alive ? () => _send(s, '\x0c') : null),
        item(Icons.cancel_outlined, 'Hentikan proses (^C)', s.alive ? () => _send(s, '\x03') : null),
        item(Icons.restart_alt, 'Mulai ulang shell', s.alive ? null : () => _restart(s)),
        const PopupMenuDivider(),
        item(Icons.add_box_outlined, 'Tab baru', _sessions.length < _maxSessions ? () => _addSession() : null),
        item(Icons.edit_outlined, 'Ganti nama tab', () => _rename(s)),
        item(Icons.zoom_in, 'Perbesar huruf', () => _setFont(_fontSize + 1)),
        item(Icons.zoom_out, 'Perkecil huruf', () => _setFont(_fontSize - 1)),
        item(_fx ? Icons.flash_off : Icons.flash_on, _fx ? 'Matikan efek' : 'Nyalakan efek',
            () => setState(() => _fx = !_fx)),
        const PopupMenuDivider(),
        item(Icons.close, 'Tutup tab', () => _requestClose(s), P.red),
      ],
    );
    if (mounted) run?.call();
  }

  Future<void> _check() async {
    bool ok;
    try {
      ok = await NativeBridge.isRootfsInstalled();
    } catch (e) {
      ok = false;
      _status = 'Tidak bisa memeriksa rootfs: ${NativeBridge.errText(e)}';
    }
    if (!mounted) return;
    setState(() => _installed = ok);
    // Pertama kali tab Alpine dibuka: pasang otomatis. Bila gagal, "Coba lagi" tampil.
    if (!ok && !_autoInstalled && _env == ShellEnvKind.alpine) {
      _autoInstalled = true;
      await _install();
      return;
    }
    if (!ok) return;
    if (_env != ShellEnvKind.alpine) return;
    await _ensureSession(ShellEnvKind.alpine);
  }

  Future<void> _install() async {
    if (_installing) return;
    setState(() {
      _installing = true;
      _status = 'Menyiapkan Linux… biarkan aplikasi terbuka.';
    });
    try {
      await NativeBridge.installRootfs();
      FrostEvents.instance.emit(LogLevel.aman, 'Rootfs Linux terpasang');
      if (mounted) _status = '';
    } catch (e) {
      FrostEvents.instance.emit(LogLevel.blokir, 'Pemasangan rootfs gagal');
      if (mounted) _status = 'Gagal: ${NativeBridge.errText(e)}';
    } finally {
      if (mounted) setState(() => _installing = false);
    }
    await _check();
  }

  Future<void> _checkTermux() async {
    bool ok;
    try {
      ok = await NativeBridge.isTermuxInstalled();
    } catch (e) {
      ok = false;
      _termuxStatus = 'Tidak bisa memeriksa Termux: ${NativeBridge.errText(e)}';
    }
    if (!mounted) return;
    setState(() => _termuxInstalled = ok);
    // Pertama kali tab Termux dibuka: unduh bootstrap otomatis (perlu internet,
    // progres di log). Bila gagal/putus, tombol "Coba lagi" tampil dan bisa diulang.
    if (!ok && !_autoTermuxInstalled && _env == ShellEnvKind.termux) {
      _autoTermuxInstalled = true;
      await _installTermux();
      return;
    }
    if (!ok) return;
    if (_env != ShellEnvKind.termux) return;
    await _ensureSession(ShellEnvKind.termux);
  }

  Future<void> _installTermux() async {
    if (_termuxInstalling) return;
    setState(() {
      _termuxInstalling = true;
      _termuxStatus = 'Mengunduh Termux… biarkan aplikasi terbuka. Internet harus tersambung.';
    });
    try {
      await NativeBridge.installTermux();
      FrostEvents.instance.emit(LogLevel.aman, 'Termux terpasang');
      if (mounted) _termuxStatus = '';
    } catch (e) {
      FrostEvents.instance.emit(LogLevel.blokir, 'Pemasangan Termux gagal');
      if (mounted) _termuxStatus = 'Gagal: ${NativeBridge.errText(e)}';
    } finally {
      if (mounted) setState(() => _termuxInstalling = false);
    }
    await _checkTermux();
  }

  /// Pastikan lingkungan [kind] punya sesi pertama (dan jalankan perintah
  /// pintasan yang mengantre khusus untuk Alpine, seperti sebelumnya).
  Future<void> _ensureSession(ShellEnvKind kind) async {
    final list = _sessionsByEnv[kind]!;
    if (list.isEmpty || (_pending != null && kind == ShellEnvKind.alpine && list.length < _maxSessions)) {
      // _addSession memakai _env aktif; samakan dulu bila dipanggil lintas tab.
      final prev = _env;
      _env = kind;
      await _addSession();
      _env = prev;
      return;
    }
    if (_pending != null && kind == ShellEnvKind.alpine) {
      final s = list[_activeByEnv[kind]!.clamp(0, list.length - 1)];
      s.pty?.write(const Utf8Encoder().convert('$_pending\r'));
      _pending = null;
    }
  }

  /// Jembatan `forge` harus siap sebelum proot dimulai (bind mount).
  Future<void> _ensureBridge() async {
    if (_forge != null) return;
    final paths = await NativeBridge.linuxPaths();
    if (!mounted) return;
    final b = ForgeBridge(
      container: ProviderScope.containerOf(context, listen: false),
      tmpDir: paths['tmp']!,
      rootfs: paths['rootfs']!,
    );
    _forge = b;
    await b.start();
  }

  Future<void> _addSession() async {
    if (_sessions.length >= _maxSessions) return;
    final s = _Session(_nextId++, _env);
    setState(() {
      _sessions.add(s);
      _active = _sessions.length - 1;
    });
    await _spawn(s);
  }

  Future<void> _spawn(_Session s) async {
    // Perintah pintasan hanya untuk Alpine (ShellCommand lama); dipakai sekali
    // saja dan tidak diulang diam-diam bila shell gagal.
    final queued = s.env == ShellEnvKind.alpine ? _pending : null;
    if (s.env == ShellEnvKind.alpine) _pending = null;
    try {
      final paths = s.env == ShellEnvKind.termux
          ? await NativeBridge.termuxPaths()
          : await NativeBridge.linuxPaths();
      // Diagnostik: tanpa libproot.so shell tidak bisa jalan; beri tahu, jangan crash.
      if (!File(paths['proot']!).existsSync() || !File(paths['loader']!).existsSync()) {
        const msg = 'libproot.so / libproot_loader.so tidak ditemukan. '
            'Taruh di android/app/src/main/jniLibs/arm64-v8a/ lalu build ulang (docs/SETUP.md).';
        s.terminal.write('\x1b[31m$msg\x1b[0m\r\n');
        FrostEvents.instance.emit(LogLevel.blokir, 'Engine: proot tidak ditemukan');
        if (mounted) setState(() => _fatal = msg);
        return;
      }
      // Jembatan `forge` hanya untuk Alpine (bind mount ke rootfs-nya).
      if (s.env == ShellEnvKind.alpine) await _ensureBridge();
      final spec = s.env == ShellEnvKind.termux
          ? await TermuxEnv.build()
          : await LinuxEnv.build();
      final Pty pty;
      try {
        pty = Pty.start(
          spec.exe,
          arguments: spec.args,
          environment: spec.env,
          columns: s.terminal.viewWidth,
          rows: s.terminal.viewHeight,
        );
      } catch (e) {
        s.terminal.write('\x1b[31mGagal memulai shell: $e\x1b[0m\r\n');
        FrostEvents.instance.emit(
            LogLevel.blokir, s.env == ShellEnvKind.termux ? 'Shell Termux gagal dimulai' : 'Shell Linux gagal dimulai');
        if (mounted) setState(() => s.exitCode = -1);
        return;
      }
      s.pty = pty;
      s.exitCode = null;
      _fatal = null;
      _syncShellFlag();

      // onOutput/onResize dipasang SEBELUM output dibaca, dan ukuran dikirim ulang
      // (viewWidth/viewHeight bisa belum final saat Pty.start dipanggil).
      s.terminal.onOutput = (d) {
        final view = _live;
        if (view != null) {
          view._send(s, d);
        } else {
          pty.write(const Utf8Encoder().convert(d));
        }
      };
      s.terminal.onResize = (w, h, pw, ph) => pty.resize(h, w);
      var sent = queued == null;
      void runQueued() {
        if (sent || !identical(s.pty, pty) || s.exitCode != null) return;
        sent = true;
        pty.write(const Utf8Encoder().convert('$queued\r'));
      }

      pty.output.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).listen((text) {
        s.terminal.write(text);
        // keluaran pertama = shell sudah hidup; beri jeda singkat sampai prompt siap
        if (!sent) Timer(const Duration(milliseconds: 250), runQueued);
      }, onError: (_) {});
      pty.resize(s.terminal.viewHeight, s.terminal.viewWidth);
      if (!sent) Timer(const Duration(seconds: 3), runQueued); // shell tanpa keluaran awal

      FrostEvents.instance.emit(
          LogLevel.aman,
          s.env == ShellEnvKind.termux ? 'Shell Termux (pkg) dimulai' : 'Shell Linux (proot) dimulai');
      pty.exitCode.then((c) {
        if (!identical(s.pty, pty)) return; // sesi sudah diganti oleh mulai ulang
        s.exitCode = c;
        _syncShellFlag();
        s.terminal.write('\r\n\x1b[2m[proses selesai: $c]\x1b[0m\r\n');
        FrostEvents.instance.emit(
            c == 0 ? LogLevel.info : LogLevel.waspada,
            s.env == ShellEnvKind.termux ? 'Shell Termux berhenti (kode $c)' : 'Shell Linux berhenti (kode $c)');
        final view = _live;
        if (view != null && view.mounted) view.setState(() {});
      });
      s.terminal.write(_bannerFor(s.env, _distroName));
      if (mounted) setState(() {});
    } catch (e) {
      s.terminal.write('\x1b[31mGalat: ${NativeBridge.errText(e)}\x1b[0m\r\n');
      if (mounted) setState(() => s.exitCode = -1);
    }
  }

  void _syncShellFlag() {
    final anyAlive = _sessionsByEnv.values.any((list) => list.any((s) => s.alive));
    EngineMonitor.instance.shellRunning = anyAlive;
    // Foreground service mengikuti keadaan shell: hidup selama ada sesi,
    // berhenti sendiri bila semua sesi mati. Pemanggilan dibungkus try
    // agar kegagalan service tidak mengganggu terminal.
    final view = _live;
    if (view == null) return;
    if (anyAlive && !view._svcOn) {
      view._svcOn = true;
      NativeBridge.terminalServiceStart().catchError((_) {});
      if (view._wakeLock) {
        NativeBridge.terminalWakeLock(true).catchError((_) {});
      }
    } else if (!anyAlive && view._svcOn) {
      view._svcOn = false;
      NativeBridge.terminalServiceStop().catchError((_) {});
    }
  }

  Future<void> _restart(_Session s) async {
    s.pty?.kill();
    s.pty = null;
    s.exitCode = null;
    s.terminal.write('\r\n\x1b[2m── sesi dimulai ulang ──\x1b[0m\r\n');
    setState(() {});
    await _spawn(s);
  }

  void _close(_Session s) {
    s.pty?.kill();
    s.terminal.onOutput = null;
    s.terminal.onResize = null;
    final list = _sessionsByEnv[s.env]!;
    final i = list.indexOf(s);
    setState(() {
      list.remove(s);
      _activeByEnv[s.env] = list.isEmpty ? 0 : (i - 1).clamp(0, list.length - 1);
    });
    _syncShellFlag();
    // Buat sesi pengganti hanya bila lingkungannya yang sedang tampil.
    if (list.isEmpty && s.env == _env) _addSession();
  }

  @override
  void dispose() {
    // Sesi shell dan jembatan forge sengaja dibiarkan hidup.
    _intentTimer?.cancel();
    if (identical(_live, this)) _live = null;
    super.dispose();
  }

  void _toast(String m) {
    final ms = ScaffoldMessenger.maybeOf(context);
    ms?.hideCurrentSnackBar();
    ms?.showSnackBar(SnackBar(content: Text(m, style: mono(11.5)), duration: const Duration(seconds: 2)));
  }

  Future<void> _copy() async {
    final s = _cur;
    if (s == null) return;
    final sel = s.controller.selection;
    if (sel == null) {
      _toast('Tahan dan seret di terminal untuk memilih teks');
      return;
    }
    final text = s.terminal.buffer.getText(sel);
    await Clipboard.setData(ClipboardData(text: text));
    s.controller.clearSelection();
    _toast('Disalin');
  }

  Future<void> _paste() async {
    final s = _cur;
    if (s == null || !s.alive) return;
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text;
    if (t == null || t.isEmpty) return;
    s.terminal.paste(t);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final checking = _env == ShellEnvKind.termux ? _termuxInstalled == null : _installed == null;
    if (checking) {
      return Center(child: CircularProgressIndicator(color: P.orange));
    }
    if (!_envReady) {
      final isTermux = _env == ShellEnvKind.termux;
      final installing = _envInstalling;
      final status = isTermux ? _termuxStatus : _status;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _envSwitch(),
            const SizedBox(height: 16),
            Text(isTermux ? 'Termux belum terpasang' : 'Linux belum terpasang', style: mono(12.5, color: P.ink)),
            const SizedBox(height: 12),
            if (installing)
              SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: P.orange))
            else
              _chip(
                  status.startsWith('Gagal') ? 'Coba lagi' : (isTermux ? 'Pasang Termux (pkg)' : 'Pasang $_distroName'),
                  P.orange,
                  isTermux ? _installTermux : _install),
            if (status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(status, textAlign: TextAlign.center, style: mono(11.5, color: P.dim)),
              ),
          ]),
        ),
      );
    }
    final cur = _cur;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titleBar(cur),
        if (_desktop && _env == ShellEnvKind.alpine)
          const Expanded(key: ValueKey('desktop'), flex: 3, child: DesktopPanel()),
        Expanded(
          key: const ValueKey('shell'),
          flex: 2,
          child: Listener(
            onPointerDown: _pinchDown,
            onPointerMove: _pinchMove,
            onPointerUp: _pinchEnd,
            onPointerCancel: _pinchEnd,
            child: Container(
            decoration: BoxDecoration(
              color: Color.lerp(P.bg, Colors.black, .55),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
            ),
            child: TerminalFx(
              enabled: _fx,
              rain: P.green,
              glow: P.cyan,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: _sessions.isEmpty
                ? Center(child: CircularProgressIndicator(color: P.orange))
                : IndexedStack(
                    index: _active.clamp(0, _sessions.length - 1),
                    children: [
                      for (final s in _sessions)
                        TerminalView(
                          s.terminal,
                          key: ObjectKey(s),
                          controller: s.controller,
                          theme: _geTheme,
                          textStyle: TerminalStyle(fontSize: _fontSize),
                          backgroundOpacity: 0,
                        ),
                    ],
                  ),
              ),
            ),
          ),
          ),
        ),
        _statusBar(cur),
        if (cur != null && cur.exitCode != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(
                child: Text(
                  _fatal ?? 'Shell berhenti (kode ${cur.exitCode})',
                  style: mono(10.5, color: P.orange),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _chip('Mulai ulang', P.green, () => _restart(cur)),
            ]),
          ),
        const SizedBox(height: 8),
        _keyBar(),
      ]),
    );
  }

  /// Pemilih lingkungan: Termux (pkg) | Linux Alpine (proot).
  Widget _envSwitch() {
    Widget seg(String label, ShellEnvKind kind, IconData icon) {
      final on = _env == kind;
      return Expanded(
        child: GestureDetector(
          onTap: () => _setEnv(kind),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: on ? P.orange.withOpacity(.22) : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: on ? P.orange : P.line18),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 14, color: on ? P.orange : P.dim),
              const SizedBox(width: 6),
              Text(label, style: mono(10.5, color: on ? P.orange : P.dim, w: FontWeight.w700)),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: P.panel,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: P.line18),
      ),
      child: Row(children: [
        seg('Termux', ShellEnvKind.termux, Icons.terminal),
        const SizedBox(width: 3),
        seg('Linux', ShellEnvKind.alpine, Icons.code),
      ]),
    );
  }

  /// Bilah judul jendela: titik status, prompt, ukuran layar, dan jam.
  Widget _titleBar(_Session? s) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: P.panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      ),
      child: Row(children: [
        IconButton(
          tooltip: 'Menu terminal',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.menu, size: 20, color: P.cyan),
          onPressed: _openMenu,
        ),
        // Desktop/VNC hanya untuk Alpine; di Termux tombol ini memilih tab Termux.
        if (_env == ShellEnvKind.alpine)
          IconButton(
            tooltip: 'Desktop (VNC)',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.desktop_windows_outlined, size: 18, color: _desktop ? P.orange : P.cyan),
            onPressed: _toggleDesktop,
          )
        else
          IconButton(
            tooltip: 'Ke Linux Alpine',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.code, size: 18, color: P.cyan),
            onPressed: () => _setEnv(ShellEnvKind.alpine),
          ),
        PulseDot(size: 7, color: (s?.alive ?? false) ? P.green : P.red, animate: _fx),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${_env == ShellEnvKind.termux ? 'termux' : 'root'}@nordix — ${s?.title ?? 'sh'}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(11, color: P.ink, w: FontWeight.w700)),
        ),
        // Pemilih lingkungan ringkas di bilah judul.
        GestureDetector(
          onTap: () => _setEnv(_env == ShellEnvKind.termux ? ShellEnvKind.alpine : ShellEnvKind.termux),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: P.orange.withOpacity(.18),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: P.orange.withOpacity(.6)),
            ),
            child: Text(_env == ShellEnvKind.termux ? 'TERMUX ▾' : 'LINUX ▾',
                style: mono(9.5, color: P.orange, w: FontWeight.w700)),
          ),
        ),
        const SizedBox(width: 6),
        StreamBuilder<int>(
          stream: _tick,
          builder: (_, __) {
            final t = DateTime.now();
            return Text('${two(t.hour)}:${two(t.minute)}:${two(t.second)}', style: mono(10.5, color: P.cyan));
          },
        ),
      ]),
    );
  }

  /// Bilah status di bawah terminal: keadaan shell, ukuran layar, huruf, dan tab.
  Widget _statusBar(_Session? s) => StreamBuilder<int>(
        stream: _tick,
        builder: (_, __) {
          final alive = s?.alive ?? false;
          final dim = mono(9.5, color: P.dim);
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Row(children: [
              Icon(Icons.circle, size: 7, color: alive ? P.green : P.red),
              const SizedBox(width: 6),
              Text(alive ? 'AKTIF' : 'BERHENTI', style: mono(9.5, color: alive ? P.green : P.red, w: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(child: Text(_envLabel(_env, _distroName), maxLines: 1, overflow: TextOverflow.ellipsis, style: dim)),
              if (s != null) Text('${s.terminal.viewWidth}×${s.terminal.viewHeight}  ·  ', style: dim),
              Text('${_fontSize.toStringAsFixed(1)} pt  ·  tab ${_sessions.isEmpty ? 0 : _active + 1}/${_sessions.length}', style: dim),
            ]),
          );
        },
      );

  /// Menu garis tiga: sesi, edit, perintah, tampilan, dan pengaturan.
  Future<void> _openMenu() async {
    final run = await showModalBottomSheet<VoidCallback>(
      context: context,
      backgroundColor: P.panel,
      isScrollControlled: true,
      builder: (sheet) {
        final s = _cur;
        final alive = s?.alive ?? false;
        Widget item(IconData icon, String label, VoidCallback? run, {String? sub, Color? color}) => ListTile(
              dense: true,
              enabled: run != null,
              leading: Icon(icon, size: 18, color: run == null ? P.faint : (color ?? P.cyan)),
              title: Text(label, style: mono(11.5, color: run == null ? P.faint : (color ?? P.ink))),
              subtitle: sub == null ? null : Text(sub, style: mono(9, color: P.dim)),
              onTap: () => Navigator.pop(sheet, run),
            );
        Widget head(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: Text(t, style: mono(9.5, color: P.orange, w: FontWeight.w700)),
            );
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .75),
            child: ListView(shrinkWrap: true, children: [
              head('LINGKUNGAN'),
              item(Icons.terminal, 'Termux (pkg)', () => _setEnv(ShellEnvKind.termux),
                  sub: _env == ShellEnvKind.termux ? 'sedang aktif' : 'bootstrap resmi via proot'),
              item(Icons.code, 'Linux Alpine (proot)', () => _setEnv(ShellEnvKind.alpine),
                  sub: _env == ShellEnvKind.alpine ? 'sedang aktif' : 'root semu, apk'),
              if (_env == ShellEnvKind.alpine)
                item(Icons.desktop_windows_outlined, _desktop ? 'Tutup Desktop' : 'Desktop (VNC)', _toggleDesktop),
              head('DISTRO LINUX'),
              item(Icons.radio_button_checked, 'Alpine Linux 3.20', () => _setDistro('alpine', 'Alpine Linux 3.20'),
                  sub: _distro == 'alpine' ? 'distro aktif · apk' : 'root semu · apk'),
              item(Icons.radio_button_off, 'Ubuntu 24.04 (base)', () => _setDistro('ubuntu', 'Ubuntu 24.04 (base)'),
                  sub: _distro == 'ubuntu' ? 'distro aktif · apt' : 'root semu · apt'),
              item(Icons.radio_button_off, 'Debian 12 (rootfs Nordix)', () => _setDistro('debian', 'Debian 12 (rootfs Nordix)'),
                  sub: _distro == 'debian' ? 'distro aktif · apt, terikat di APK' : 'root semu · apt, terikat di APK'),
              head('PENYIMPANAN & SESI LATAR'),
              item(_storageEnabled ? Icons.folder_open : Icons.folder_outlined,
                  _storageEnabled ? 'Akses /sdcard: aktif' : 'Akses /sdcard: nonaktif',
                  () => _setStorage(!_storageEnabled),
                  sub: _storageFull
                      ? 'seluruh penyimpanan HP di /sdcard untuk sesi baru'
                      : 'folder app di /sdcard; izinkan "Akses semua file" untuk seluruh HP'),
              item(_svcOn ? Icons.pause_circle_filled : Icons.play_circle_outline,
                  _svcOn ? 'Sesi latar: aktif (notifikasi Berhenti)' : 'Sesi latar: nonaktif',
                  () => _setSvc(!_svcOn),
                  sub: 'foreground service menjaga shell tetap hidup'),
              item(_wakeLock ? Icons.wb_sunny : Icons.wb_sunny_outlined,
                  _wakeLock ? 'Tetap bangun (wakelock): aktif' : 'Tetap bangun (wakelock): nonaktif',
                  () async {
                setState(() => _wakeLock = !_wakeLock);
                try {
                  await NativeBridge.terminalWakeLock(_wakeLock);
                } catch (_) {}
              }, sub: 'CPU tetap jalan walau layar mati; boros baterai'),
              item(_autostart ? Icons.power : Icons.power_outlined,
                  _autostart ? 'Mulai otomatis: aktif' : 'Mulai otomatis: nonaktif',
                  () async {
                setState(() => _autostart = !_autostart);
                try {
                  await NativeBridge.setBootAutostart(_autostart);
                } catch (_) {}
              }, sub: 'jalankan ~/.boot setelah HP dinyalakan ulang'),
              head('SESI'),
              for (var i = 0; i < _sessions.length; i++)
                item(i == _active ? Icons.radio_button_checked : Icons.radio_button_off, _sessions[i].title,
                    () => setState(() => _active = i)),
              item(Icons.add_box_outlined, 'Tab baru', _sessions.length < _maxSessions ? () => _addSession() : null),
              item(Icons.edit_outlined, 'Ganti nama tab', s == null ? null : () => _rename(s)),
              item(Icons.restart_alt, 'Mulai ulang shell', s == null || alive ? null : () => _restart(s)),
              item(Icons.close, 'Tutup tab', s == null ? null : () => _requestClose(s), color: P.red),
              head('EDIT'),
              item(Icons.copy, 'Salin teks terpilih', s == null ? null : () => _copy()),
              item(Icons.paste, 'Tempel', alive ? () => _paste() : null),
              item(Icons.cancel_outlined, 'Hentikan proses (^C)', alive ? () => _send(s!, '\x03') : null),
              head('PERINTAH'),
              for (final group in _commandsFor(_env).entries)
                ExpansionTile(
                  dense: true,
                  iconColor: P.cyan,
                  collapsedIconColor: P.dim,
                  title: Text(group.key, style: mono(11.5, color: P.ink)),
                  children: [
                    for (final (label, command) in group.value)
                      item(Icons.chevron_right, label,
                          alive ? () => s!.pty?.write(const Utf8Encoder().convert('$command\r')) : null,
                          sub: command),
                  ],
                ),
              head('TAMPILAN'),
              item(Icons.zoom_in, 'Perbesar huruf', () => _setFont(_fontSize + 1)),
              item(Icons.zoom_out, 'Perkecil huruf', () => _setFont(_fontSize - 1)),
              item(_fx ? Icons.flash_off : Icons.flash_on, _fx ? 'Matikan efek' : 'Nyalakan efek',
                  () => setState(() => _fx = !_fx)),
              head('LAINNYA'),
              item(Icons.shield_outlined, 'Dasbor AEGIS',
                  () => ProviderScope.containerOf(context, listen: false)
                      .read(hubViewProvider.notifier)
                      .set(SHubView.secops)),
              item(Icons.settings_outlined, 'Pengaturan aplikasi', _openSettings),
            ]),
          ),
        );
      },
    );
    if (mounted) run?.call();
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Pengaturan')),
        body: const SettingsPage(),
      ),
    ));
  }

  Future<void> _requestClose(_Session s) async {
    if (s.alive) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: P.panel,
          title: Text('Tutup ${s.title}?', style: mono(13, color: P.ink, w: FontWeight.w700)),
          content: Text('Shell masih berjalan; proses di dalamnya akan dihentikan.',
              style: mono(11.5, color: P.dim)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Batal', style: mono(11, color: P.dim))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Tutup', style: mono(11, color: P.red))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _close(s);
  }

  Future<void> _rename(_Session s) async {
    final ctl = TextEditingController(text: s.name ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: P.panel,
        title: Text('Nama tab', style: mono(13, color: P.ink, w: FontWeight.w700)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: 14,
          style: mono(12.5, color: Colors.white),
          decoration: InputDecoration(hintText: 'sh ${s.id}', hintStyle: mono(12.5, color: P.faint)),
          onSubmitted: (t) => Navigator.pop(c, t),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, null), child: Text('Batal', style: mono(11, color: P.dim))),
          TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text('Simpan', style: mono(11, color: P.orange))),
        ],
      ),
    );
    ctl.dispose();
    if (v == null || !mounted) return;
    setState(() => s.name = v.trim().isEmpty ? null : v.trim());
  }

  /// Chip bergaya tombol cepat konsol SEC-OPS (area sentuh min. 40 px).
  Widget _chip(String label, Color c, VoidCallback onTap, {bool on = false}) =>
      NeonChip(label: label, color: c, onTap: onTap, on: on);

  /// Kirim teks ke shell sesi [s]. Ctrl/Alt "lengket" dari baris tombol berlaku untuk
  /// satu ketikan berikutnya.
  void _send(_Session s, String d) {
    final out = applyModifiers(d, ctrl: _ctrl, alt: _alt);
    if (_ctrl || _alt) setState(() => _ctrl = _alt = false);
    s.pty?.write(const Utf8Encoder().convert(out));
  }

  /// Tombol yang tidak ada di papan ketik layar ponsel. Baris utama selalu tampak;
  /// "⋯" membuka baris tambahan (navigasi halaman, kontrol, simbol, ukuran font).
  Widget _keyBar() {
    void raw(String seq) {
      final s = _cur;
      if (s != null) _send(s, seq);
    }

    Widget gap() => const SizedBox(width: 4);
    Widget k(String label, String seq) =>
        Padding(padding: const EdgeInsets.only(right: 4), child: _chip(label, P.cyan, () => raw(seq)));
    Widget toggle(String label, bool on, VoidCallback onTap) =>
        Padding(padding: const EdgeInsets.only(right: 4), child: _chip(label, P.orange, onTap, on: on));
    Widget div() => Container(
          width: 1,
          height: 22,
          margin: const EdgeInsets.only(left: 2, right: 6),
          color: P.line18,
        );

    final primary = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        k('Esc', '\x1b'),
        k('Tab', '\t'),
        toggle('Ctrl', _ctrl, () => setState(() => _ctrl = !_ctrl)),
        toggle('Alt', _alt, () => setState(() => _alt = !_alt)),
        div(),
        k('↑', '\x1b[A'),
        k('↓', '\x1b[B'),
        k('←', '\x1b[D'),
        k('→', '\x1b[C'),
        div(),
        k('^C', '\x03'),
        gap(),
      ]),
    );

    final extra = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        k('Home', '\x1b[H'),
        k('End', '\x1b[F'),
        k('PgUp', '\x1b[5~'),
        k('PgDn', '\x1b[6~'),
        div(),
        k('^D', '\x04'),
        k('^Z', '\x1a'),
        k('^L', '\x0c'),
        div(),
        k('|', '|'),
        k('~', '~'),
        k('/', '/'),
        k('-', '-'),
        div(),
        _chip('A−', P.green, () => _setFont(_fontSize - 1)),
        gap(),
        _chip('A+', P.green, () => _setFont(_fontSize + 1)),
      ]),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: primary),
        _chip('⋯', _moreKeys ? P.orange : P.cyan, () => setState(() => _moreKeys = !_moreKeys), on: _moreKeys),
      ]),
      if (_moreKeys) Padding(padding: const EdgeInsets.only(top: 4), child: extra),
    ]);
  }
}
