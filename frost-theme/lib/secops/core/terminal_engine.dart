// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'package:flutter/material.dart';

import '../data/models.dart';
import 'palette.dart';

/// Potongan teks berwarna dalam satu baris terminal.
class Seg {
  final String t;
  final Color c;
  const Seg(this.t, this.c);
}

typedef Line = List<Seg>;

/// Getter (bukan const) karena warnanya mengikuti tema aktif.
List<Seg> get terminalPrompt => [
  Seg('forge@aegis', P.orange),
  Seg(':~', P.dim),
  Seg('\$ ', P.cyan),
];

class ScanPort {
  final String port, service;
  final bool open;
  const ScanPort(this.port, this.service, this.open);
}

const scanPorts = <ScanPort>[
  ScanPort('22/tcp', 'ssh', true),
  ScanPort('80/tcp', 'http', true),
  ScanPort('443/tcp', 'https', true),
  ScanPort('3306/tcp', 'mysql', false),
  ScanPort('6379/tcp', 'redis', false),
  ScanPort('8080/tcp', 'http-alt', true),
];

Line scanPortLine(ScanPort p) => [
      Seg('  ${p.port.padRight(10)}', P.cyan),
      Seg(p.service.padRight(10), P.ink),
      Seg(p.open ? 'TERBUKA' : 'tertutup', p.open ? P.orange : P.dim),
      Seg('  +node', P.green),
    ];

Line get scanDoneLine => [
  Seg('[OK] ', P.green),
  Seg('pindai selesai — log & grafik diperbarui', P.ink),
];

/// Hasil satu perintah. Murni data: widget yang menjalankan efek sampingnya.
class CommandResult {
  /// Baris yang ditambahkan (termasuk gema perintah).
  final List<Line> lines;

  /// Hapus seluruh layar.
  final bool clear;

  /// Mulai urutan pindai (widget menjadwalkan [scanPorts] satu per satu).
  final bool startScan;

  /// Perubahan zoom peta yang diminta (+0,3 / −0,3), bila ada.
  final double? zoomDelta;

  /// Pindah ke shell Linux (tab Linux pada hub terminal Frost).
  final bool openLinuxShell;

  /// Aksi native engine: ensureVnc | startDesktop | ensureSsh | installRootfs | wipeRootfs
  final String? nativeAction;

  /// Alamat server peta yang harus disimpan; kosong = hapus, null = tidak diubah.
  final String? serverUrl;

  const CommandResult(this.lines,
      {this.clear = false,
      this.startScan = false,
      this.zoomDelta,
      this.openLinuxShell = false,
      this.nativeAction,
      this.serverUrl});
}

const _helpItems = <(String, String)>[
  ('help', 'daftar perintah ini'),
  ('status', 'status keamanan sistem'),
  ('scan', 'pindai port — menambah log & grafik'),
  ('server', 'titik peta asli: server wss://... | server off'),
  ('map zoom in', 'perbesar peta wilayah'),
  ('map zoom out', 'perkecil peta wilayah'),
  ('engine', 'status mesin: proot, rootfs, shell, VNC, SSH'),
  ('vnc', 'jalankan ensure-vnc di rootfs'),
  ('desktop', 'start desktop (VNC/XFCE) di rootfs'),
  ('ssh', 'pastikan sshd di rootfs'),
  ('install-rootfs', 'unduh & pasang Alpine rootfs'),
  ('sys', 'status perangkat nyata (CPU/RAM/baterai/jaringan)'),
  ('shell', 'buka shell Linux (proot)'),
  ('sinyal', 'cari sinyal & menara — ketik: sinyal help'),
  ('speedtest', 'uji ping, unduh, unggah (~14 MB kuota)'),
  ('run', 'jalankan perintah shell: run PERINTAH'),
  ('about', 'tentang AEGIS'),
  ('whoami', 'identitas & clearance'),
  ('clear', 'bersihkan terminal'),
];

/// Daftar perintah (untuk help dan tombol cepat).
List<String> get helpCommands => [for (final (a, _) in _helpItems) a];

/// Menafsirkan satu baris perintah. Tidak punya efek samping: aman dites.
CommandResult runCommand(String raw,
    {required Stats stats,
    required double zoom,
    List<Line>? device,
    List<Line>? engine}) {
  final re = raw.trim();
  if (re.isEmpty) return CommandResult([terminalPrompt]);

  final parts = re.split(RegExp(r'\s+'));
  final cmd = parts[0];
  // Token server tidak ikut ditampilkan.
  final shown = raw.replaceAll(RegExp(r'token=[^&\s]+'), 'token=***').replaceFirstMapped(
      RegExp(r'^(\s*sinyal\s+kunci\s+)\S+', caseSensitive: false), (m) => '${m[1]}***');
  final Line echo = [...terminalPrompt, Seg(shown, Colors.white)];

  switch (cmd) {
    case 'clear':
      return const CommandResult([], clear: true);

    case 'scan':
      return CommandResult([
        echo,
        [Seg('[SCAN] ', P.cyan), Seg('memindai port 127.0.0.1 (perangkat ini) ...', P.ink)],
      ], startScan: true);

    case 'map':
      final sub = parts.length > 1 ? parts[1].toLowerCase() : '';
      final dir = parts.length > 2 ? parts[2] : '';
      if (sub == 'zoom' && (dir == 'in' || dir == 'out')) {
        final d = dir == 'in' ? 0.3 : -0.3;
        final z = (((zoom + d) * 10).round() / 10).clamp(0.6, 3.0).toDouble();
        return CommandResult([
          echo,
          [Seg('[MAP] ', P.cyan), Seg('zoom $dir → ${dec(z)}×', P.ink)],
        ], zoomDelta: d);
      }
      return CommandResult([
        echo,
        [
          Seg('pakai: ', P.dim),
          Seg('map zoom in', P.orange),
          Seg(' / ', P.dim),
          Seg('map zoom out', P.orange),
        ],
      ]);

    case 'server':
      final arg = parts.length > 1 ? parts[1] : '';
      if (arg == 'off') {
        return CommandResult([
          echo,
          [Seg('[SERVER] ', P.cyan), Seg('alamat tersimpan dihapus', P.ink)],
        ], serverUrl: '');
      }
      final uri = Uri.tryParse(arg);
      if (uri != null && uri.scheme == 'wss' && uri.host.isNotEmpty) {
        return CommandResult([
          echo,
          [Seg('[SERVER] ', P.cyan), Seg('menyambung ke ${uri.host} ...', P.ink)],
        ], serverUrl: arg);
      }
      return CommandResult([
        echo,
        [Seg('pakai: ', P.dim), Seg('server wss://nama-host:8765/?token=TOKEN', P.orange)],
        [Seg('putus: ', P.dim), Seg('server off', P.orange)],
      ]);

    case 'engine':
      return CommandResult([
        echo,
        ...(engine ??
            [
              [Seg('status engine belum tersedia', P.dim)]
            ]),
      ]);

    case 'sys':
      return CommandResult([
        echo,
        ...(device ??
            [
              [Seg('data perangkat belum tersedia', P.dim)]
            ]),
      ]);

    // Dijalankan oleh widget (butuh sensor dan izin); di sini hanya gema.
    case 'sinyal':
    case 'speedtest':
    case 'run':
      return CommandResult([echo]);

    case 'shell':
    case 'linux':
      return CommandResult([
        echo,
        [Seg('[SHELL] ', P.cyan), Seg('membuka shell Linux ...', P.ink)],
      ], openLinuxShell: true);

    case 'vnc':
      return CommandResult([
        echo,
        [Seg('[VNC] ', P.cyan), Seg('menjalankan ensure-vnc di rootfs ...', P.ink)],
      ], nativeAction: 'ensureVnc');

    case 'desktop':
      return CommandResult([
        echo,
        [Seg('[DESKTOP] ', P.cyan), Seg('menjalankan start-desktop ...', P.ink)],
      ], nativeAction: 'startDesktop');

    case 'ssh':
      return CommandResult([
        echo,
        [Seg('[SSH] ', P.cyan), Seg('menjalankan ensure-sshd ...', P.ink)],
      ], nativeAction: 'ensureSsh');

    case 'install-rootfs':
      return CommandResult([
        echo,
        [Seg('[ROOTFS] ', P.cyan), Seg('mengunduh & memasang Alpine (bisa lama) ...', P.ink)],
      ], nativeAction: 'installRootfs');

    case 'help':
      return CommandResult([
        echo,
        [Seg('Perintah tersedia:', P.cyan)],
        for (final (a, b) in _helpItems)
          [Seg('  ${a.padRight(14)}', P.orange), Seg(b, P.ink)],
      ]);

    case 'status':
      return CommandResult([
        echo,
        [Seg('── STATUS KEAMANAN ──', P.cyan)],
        [Seg('Firewall   : ', P.dim), Seg('AKTIF', P.green), Seg(' (128 aturan)', P.ink)],
        [
          Seg('Serangan   : ', P.dim),
          Seg('${fmt(stats.attacks)} hari ini', P.orange),
          Seg(' • ${fmt(stats.perMin)}/mnt', P.ink),
        ],
        [Seg('Diblokir   : ', P.dim), Seg(fmt(stats.blocked), P.green)],
        [
          Seg('Skor aman  : ', P.dim),
          Seg('${stats.gauge.round()}/100', P.cyan),
          Seg(' • node ${stats.nodeCount}', P.ink),
        ],
      ]);

    case 'about':
      return CommandResult([
        echo,
        [
          Seg('AEGIS', P.orange),
          Seg(' — dashboard pemantauan ancaman siber.', P.ink),
        ],
        [
          Seg('Semua angka, bar, gauge & terminal berbagi data yang sama.',
              P.dim)
        ],
      ]);

    case 'whoami':
      return CommandResult([
        echo,
        [
          Seg('forge', P.orange),
          Seg(' — aegis, clearance ', P.ink),
          Seg('LEVEL 5', P.cyan),
        ],
      ]);

    default:
      return CommandResult([
        echo,
        [Seg('perintah tidak dikenal: ', P.red), Seg(cmd, P.orange)],
        [Seg('ketik ', P.dim), Seg('help', P.cyan), Seg(' untuk daftar perintah', P.dim)],
      ]);
  }
}
