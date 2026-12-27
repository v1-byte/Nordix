// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/native_bridge.dart';
import '../core/system_stats.dart';
import '../secops/data/port_probe.dart';
import 'engine_status.dart';
import 'native_actions.dart';
import '../secops/core/palette.dart';
import '../secops/core/terminal_engine.dart';
import '../secops/data/frost_data_source.dart';
import '../secops/data/models.dart';
import '../secops/state/providers.dart';
import '../secops/state/ui_state.dart';

/// Perintah `forge` di dalam shell Linux (proot).
///
/// Cara kerja: folder jembatan `<tmp>/forge-bridge` di-bind ke `/forge-bridge`
/// di rootfs. Skrip `/usr/local/bin/forge` menulis `req.<id>` berisi perintah
/// SEC-OPS, aplikasi (poll 200 ms) menjalankannya lewat `runCommand` yang sama
/// dengan konsol SEC-OPS, lalu menulis `res.<id>` berisi keluaran ber-ANSI.
class ForgeBridge {
  ForgeBridge({required this.container, required this.tmpDir, required this.rootfs});

  final ProviderContainer container;
  final String tmpDir;
  final String rootfs;
  Timer? _timer;
  bool _busy = false;

  static const mountPoint = '/forge-bridge';
  Directory get dir => Directory('$tmpDir/forge-bridge');

  static const script = r'''#!/bin/sh
# forge - akses AEGIS dari shell. Contoh: forge status | forge scan | forge map zoom in
B=/forge-bridge
[ -d "$B" ] || { echo "forge: jembatan aplikasi tidak terpasang" >&2; exit 1; }
[ $# -eq 0 ] && set -- help
id="$$.$(date +%s)"
printf '%s\n' "$*" > "$B/req.$id.tmp" && mv "$B/req.$id.tmp" "$B/req.$id" || { echo "forge: gagal menulis permintaan" >&2; exit 1; }
# perintah panjang (daemon/unduhan) diberi waktu lebih lama: 300 x 0,2 dtk = 60 dtk, unduhan 10 mnt
max=75
case "$1" in vnc|desktop|ssh|scan) max=300 ;; install-rootfs) max=3000 ;; esac
i=0
while [ ! -f "$B/res.$id" ]; do
  sleep 0.2
  i=$((i+1))
  if [ $i -gt $max ]; then
    rm -f "$B/req.$id"
    echo "forge: aplikasi tidak merespons (buka tab AEGIS)" >&2
    exit 1
  fi
done
cat "$B/res.$id"; rm -f "$B/res.$id"
''';

  /// Pasang skrip ke rootfs dan mulai memantau permintaan.
  Future<void> start() async {
    await dir.create(recursive: true);
    await _cleanStale();
    final f = File('$rootfs/usr/local/bin/forge');
    await f.parent.create(recursive: true);
    await f.writeAsString(script);
    try {
      await Process.run('chmod', ['755', f.path]);
    } catch (_) {}
    _timer ??= Timer.periodic(const Duration(milliseconds: 200), (_) => _poll());
  }

  /// Buang sisa permintaan/jawaban dari sesi sebelumnya (mis. aplikasi ditutup paksa).
  Future<void> _cleanStale() async {
    try {
      await for (final e in dir.list()) {
        final name = e.uri.pathSegments.last;
        if (e is File && (name.startsWith('req.') || name.startsWith('res.'))) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    if (_busy) return;
    _busy = true;
    try {
      await for (final e in dir.list()) {
        final name = e.uri.pathSegments.last;
        if (e is! File || !name.startsWith('req.') || name.endsWith('.tmp')) continue;
        final id = name.substring(4);
        String cmd;
        try {
          cmd = (await e.readAsString()).trim();
          await e.delete();
        } catch (_) {
          continue;
        }
        String out;
        try {
          out = await _handle(cmd);
        } catch (err) {
          // Tanpa jawaban skrip `forge` menunggu 15 dtk lalu menyerah: selalu balas, walau galat.
          out = '\x1b[31mforge: galat internal: ${NativeBridge.errText(err)}\x1b[0m\n';
        }
        final tmp = File('${dir.path}/res.$id.tmp');
        await tmp.writeAsString(out);
        await tmp.rename('${dir.path}/res.$id');
      }
    } catch (_) {
      /* folder belum ada / sedang ditulis: coba lagi pada tik berikutnya */
    } finally {
      _busy = false;
    }
  }

  Future<String> _handle(String cmd) async {
    final res = runCommand(
      cmd,
      stats: container.read(snapshotProvider).stats,
      zoom: container.read(mapViewProvider).zoom,
      device: deviceStatusLines(SystemStatsService.instance.last),
      engine: engineStatusLines(await EngineMonitor.instance.refresh()),
    );
    // Jangan sampai token tercatat di log; perintah ini hanya untuk konsol SEC-OPS.
    if (res.serverUrl != null) return 'Jalankan "server" dari konsol SEC-OPS, bukan dari shell.\n';
    FrostEvents.instance.emit(
      res.startScan ? LogLevel.waspada : LogLevel.info,
      'shell Linux: forge ${cmd.isEmpty ? 'help' : cmd}',
    );
    if (res.clear) return '\x1b[2J\x1b[H';
    if (res.zoomDelta != null) container.read(mapViewProvider.notifier).zoomBy(res.zoomDelta!);
    final lines = <Line>[
      // buang gema prompt (baris pertama berawalan prompt): shell sudah menampilkannya
      for (final l in res.lines.skip(res.lines.isNotEmpty && cmd.isNotEmpty ? 1 : 0)) l,
    ];
    if (res.startScan) {
      final ports = await realScan();
      for (final p in ports) {
        if (p.open) container.read(dataSourceProvider).scanStep();
        lines.add(scanPortLine(p));
      }
      lines.add(scanDoneLine);
    }
    if (res.openLinuxShell) {
      lines
        ..clear()
        ..add([Seg('Anda sudah berada di shell Linux.', P.dim)]);
    }
    if (res.nativeAction != null) {
      try {
        final msg = await runNativeAction(res.nativeAction!);
        await EngineMonitor.instance.refresh();
        lines.add([Seg('[OK] ', P.green), Seg(firstLine(msg), P.ink)]);
        lines.addAll(engineStatusLines(EngineMonitor.instance.last));
      } catch (e) {
        final err = NativeBridge.errText(e);
        FrostEvents.instance.emit(LogLevel.blokir, 'Engine: ${res.nativeAction} gagal');
        final errLines = err.split('\n').where((l) => l.trim().isNotEmpty).toList();
        for (var i = 0; i < errLines.length; i++) {
          lines.add([Seg(i == 0 ? '[ERR] ' : '      ', P.red), Seg(errLines[i], P.ink)]);
        }
      }
    }
    return '${lines.map(_ansi).join('\n')}\n';
  }

  static int _b(double v) => (v * 255).round().clamp(0, 255).toInt();

  static String _ansi(Line l) => [
        for (final s in l)
          '\x1b[38;2;${_b(s.c.r)};${_b(s.c.g)};${_b(s.c.b)}m${s.t}\x1b[0m',
      ].join();
}
