import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/port_probe.dart';
import 'package:frost_theme/terminal/engine_status.dart';

void main() {
  test('probePort: true untuk port yang mendengarkan, false untuk yang tertutup', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final open = server.port;
    expect(await probePort('127.0.0.1', open), isTrue);
    await server.close();
    expect(await probePort('127.0.0.1', open), isFalse);
  });

  test('realScan memetakan semua port daftar dan menjaga layanan', () async {
    final r = await realScan();
    expect(r.map((p) => p.port), ['22/tcp', '80/tcp', '443/tcp', '3306/tcp', '6379/tcp', '8080/tcp']);
    expect(r.first.service, 'ssh');
  });

  test('engineStatusLines: tanpa data memberi pesan; dengan data menandai proot', () {
    String t(List l) => l.map((x) => (x as List).map((s) => s.t).join()).join('\n');
    expect(t(engineStatusLines(null)), contains('belum dibaca'));
    const s = EngineStatus(
        prootOk: false,
        rootfsInstalled: true,
        shellRunning: false,
        vnc: true,
        ssh: false,
        bridgeFiles: 2);
    final txt = t(engineStatusLines(s));
    expect(txt, contains('TIDAK ADA'));
    expect(txt, contains('2/4 berkas'));
    expect(txt, contains('VNC :5901'));
  });
}
