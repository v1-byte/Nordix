import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/core/system_stats.dart';
import 'package:frost_theme/secops/data/frost_data_source.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/data/simulated_data_source.dart';

void main() {
  late StreamController<SystemSnapshot> sys;
  late StreamController<FrostEvent> ev;
  late FrostDataSource ds;

  setUp(() {
    sys = StreamController<SystemSnapshot>.broadcast();
    ev = StreamController<FrostEvent>.broadcast();
    ds = FrostDataSource(
      SimulatedDataSource(tickInterval: const Duration(hours: 1)),
      system: sys.stream,
      events: ev.stream,
    )..start();
  });

  tearDown(() {
    ds.dispose();
    sys.close();
    ev.close();
  });

  test('tanpa data nyata, potret sama dengan sumber dalam', () {
    expect(ds.current.logs, hasLength(6));
    expect(ds.current.logs.first.msg, isNot(contains('Shell')));
  });

  test('peristiwa terminal tampil di atas log dan jumlah log tetap', () async {
    final n = ds.current.logs.length;
    ev.add(const FrostEvent(LogLevel.aman, 'Shell Linux (proot) dimulai'));
    await Future<void>.delayed(Duration.zero);
    final logs = ds.current.logs;
    expect(logs.first.msg, 'Shell Linux (proot) dimulai');
    expect(logs.first.level, LogLevel.aman);
    expect(logs.length, n);
  });

  test('throughput jaringan nyata menjadi titik terbaru grafik trafik', () async {
    sys.add(const SystemSnapshot(netBps: 625000)); // 5 Mbps -> 50
    await Future<void>.delayed(Duration.zero);
    expect(ds.current.traffic.last, closeTo(50, 0.001));
  });

  test('CPU > 90% memunculkan peringatan sekali per 30 dtk', () async {
    sys.add(const SystemSnapshot(cpu: .95));
    sys.add(const SystemSnapshot(cpu: .97));
    await Future<void>.delayed(Duration.zero);
    final hits = ds.current.logs.where((l) => l.msg.startsWith('CPU perangkat')).length;
    expect(hits, 1);
  });

  test('deviceStatusLines tanpa data memberi pesan, dengan data memuat angka', () {
    expect(deviceStatusLines(null).single.map((s) => s.t).join(), contains('belum tersedia'));
    final txt = deviceStatusLines(const SystemSnapshot(cpu: .5, battery: .8, charging: true))
        .map((l) => l.map((s) => s.t).join())
        .join('\n');
    expect(txt, contains('50%'));
    expect(txt, contains('(mengisi)'));
  });
}
