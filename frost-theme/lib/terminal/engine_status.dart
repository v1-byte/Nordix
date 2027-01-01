// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart' show Color;

import '../core/native_bridge.dart';
import '../secops/core/palette.dart';
import '../secops/core/terminal_engine.dart';
import '../secops/data/frost_data_source.dart';
import '../secops/data/models.dart';
import '../secops/data/port_probe.dart';

/// Status mesin S-Terminal pada satu waktu.
class EngineStatus {
  const EngineStatus({
    required this.prootOk,
    required this.rootfsInstalled,
    required this.shellRunning,
    required this.vnc,
    required this.ssh,
    required this.bridgeFiles,
  });

  final bool prootOk; // libproot.so + libproot_loader.so ada
  final bool rootfsInstalled;
  final bool shellRunning;
  final bool vnc; // 127.0.0.1:5901 (TigerVNC :1, engine Nordix)
  final bool ssh; // sshd di 22 / 2222 / 8022
  final int bridgeFiles; // berkas /run/android-* (jembatan jaringan Nordix) di rootfs

  /// Kunci perbandingan untuk mendeteksi perubahan.
  List<Object> get key => [prootOk, rootfsInstalled, shellRunning, vnc, ssh, bridgeFiles > 0];
}

/// Menyimpan status shell (diisi TerminalPage) dan memantau mesin tiap 10 dtk.
/// Setiap perubahan menjadi peristiwa di Log SEC-OPS.
class EngineMonitor {
  EngineMonitor._();
  static final EngineMonitor instance = EngineMonitor._();

  bool shellRunning = false;
  EngineStatus? last;
  Timer? _timer;
  bool _busy = false;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 10), (_) => refresh());
    refresh();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<EngineStatus> refresh() async {
    if (_busy && last != null) return last!;
    _busy = true;
    try {
      final next = await _read();
      final prev = last;
      last = next;
      if (prev != null) _diff(prev, next);
      return next;
    } finally {
      _busy = false;
    }
  }

  Future<EngineStatus> _read() async {
    // Prefer native engineStatus (lebih akurat & satu sumber kebenaran)
    try {
      final m = await NativeBridge.engineStatus();
      return EngineStatus(
        prootOk: m['prootOk'] == true,
        rootfsInstalled: m['rootfsInstalled'] == true,
        shellRunning: shellRunning,
        vnc: m['vnc'] == true,
        ssh: m['ssh'] == true,
        bridgeFiles: (m['bridgeFiles'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      /* fallback ke cara lama */
    }

    var proot = false, rootfs = false;
    var bridge = 0;
    try {
      final p = await NativeBridge.linuxPaths();
      proot = File(p['proot']!).existsSync() && File(p['loader']!).existsSync();
      rootfs = await NativeBridge.isRootfsInstalled();
      if (rootfs) {
        for (final f in ['android-wifi', 'android-bluetooth', 'android-kernel', 'android-network']) {
          if (File('${p['rootfs']}/run/$f').existsSync()) bridge++;
        }
      }
    } catch (_) {
      /* bukan Android / saluran native tidak ada */
    }
    final vnc = await probePort(kScanHost, 5901);
    var ssh = false;
    for (final port in const [22, 2222, 8022]) {
      if (await probePort(kScanHost, port)) {
        ssh = true;
        break;
      }
    }
    return EngineStatus(
      prootOk: proot,
      rootfsInstalled: rootfs,
      shellRunning: shellRunning,
      vnc: vnc,
      ssh: ssh,
      bridgeFiles: bridge,
    );
  }

  void _diff(EngineStatus a, EngineStatus b) {
    void ev(bool was, bool now, String name) {
      if (was == now) return;
      FrostEvents.instance.emit(now ? LogLevel.aman : LogLevel.waspada,
          'Engine: $name ${now ? 'aktif' : 'berhenti'}');
    }

    ev(a.prootOk, b.prootOk, 'proot');
    ev(a.rootfsInstalled, b.rootfsInstalled, 'rootfs Linux');
    ev(a.vnc, b.vnc, 'VNC :5901');
    ev(a.ssh, b.ssh, 'SSH');
    ev(a.bridgeFiles > 0, b.bridgeFiles > 0, 'jembatan jaringan Android');
  }
}

/// Baris untuk perintah `engine` (konsol S-Terminal dan `forge engine`).
List<Line> engineStatusLines(EngineStatus? s) {
  if (s == null) {
    return [
      [Seg('status engine belum dibaca — coba lagi sebentar', P.dim)]
    ];
  }
  Line row(String k, bool ok, String yes, String no) => [
        Seg('${k.padRight(11)}: ', P.dim),
        Seg(ok ? yes : no, ok ? P.green : P.orange),
      ];
  Color c = s.prootOk ? P.green : P.red;
  return [
    [Seg('── ENGINE AEGIS ──', P.cyan)],
    [Seg('proot      : ', P.dim), Seg(s.prootOk ? 'ADA' : 'TIDAK ADA (taruh libproot.so di jniLibs)', c)],
    row('Rootfs', s.rootfsInstalled, 'terpasang', 'belum terpasang'),
    row('Shell', s.shellRunning, 'berjalan', 'berhenti'),
    row('VNC :5901', s.vnc, 'aktif', 'mati'),
    row('SSH', s.ssh, 'aktif', 'mati'),
    row('Jembatan', s.bridgeFiles > 0, '${s.bridgeFiles}/4 berkas', 'tidak ada'),
  ];
}
