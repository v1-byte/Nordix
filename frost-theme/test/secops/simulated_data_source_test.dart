import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/data/simulated_data_source.dart';

SimulatedDataSource make({int seed = 7}) => SimulatedDataSource(
      random: Random(seed),
      clock: () => DateTime(2026, 1, 1, 9, 5, 7),
    );

void main() {
  test('nowHms memakai format HH:mm:ss dengan nol di depan', () {
    expect(nowHms(DateTime(2026, 1, 1, 9, 5, 7)), '09:05:07');
  });

  test('potret awal sesuai data dasar', () {
    final s = make().current;
    expect(s.live, isTrue);
    expect(s.stats.attacks, 132449);
    expect(s.stats.nodeCount, 26);
    expect(s.threats.map((t) => t.name),
        ['Phishing', 'DDoS', 'Malware', 'Ransomware', 'Brute force']);
    expect(s.countries.first.name, 'USA');
    expect(s.bigBars, hasLength(18));
    expect(s.smallBars, hasLength(12));
    expect(s.logs, hasLength(6));
  });

  test('seed sama menghasilkan urutan data yang sama', () {
    final a = make(seed: 1)..tick();
    final b = make(seed: 1)..tick();
    expect(a.current.stats.attacks, b.current.stats.attacks);
    expect(a.current.stats.perMin, b.current.stats.perMin);
  });

  test('tick memajukan counter dan mempublikasikan ke stream', () async {
    final ds = make();
    final received = <ThreatSnapshot>[];
    final sub = ds.snapshots.listen(received.add);
    final before = ds.current.stats;
    ds.tick();
    await Future<void>.delayed(Duration.zero);
    expect(received, hasLength(1));
    expect(received.single.stats.attacks, greaterThan(before.attacks));
    expect(received.single.stats.blocked, greaterThanOrEqualTo(before.blocked));
    await sub.cancel();
    ds.dispose();
  });

  test('nilai tetap dalam batas selama 500 tick', () {
    final ds = make(seed: 99);
    for (var i = 0; i < 500; i++) {
      ds.tick();
      final s = ds.current;
      expect(s.stats.perMin, inInclusiveRange(240, 520));
      expect(s.stats.activeIps, inInclusiveRange(900, 2600));
      expect(s.stats.accuracy, inInclusiveRange(98.6, 99.9));
      expect(s.stats.gauge, inInclusiveRange(62, 96));
      for (final t in s.threats) {
        expect(t.val, inInclusiveRange(10, 96));
      }
      for (final c in s.countries) {
        expect(c.val, inInclusiveRange(40, 99));
      }
      expect(s.donut[2], greaterThanOrEqualTo(6));
      expect(s.pie[2], greaterThanOrEqualTo(6));
      expect(s.logs.length, lessThanOrEqualTo(8));
      expect(s.stats.nodeCount, lessThanOrEqualTo(35));
    }
  });

  test('log baru tiap 4 tick, id naik, waktu dari clock suntikan', () {
    final ds = make();
    final firstId = ds.current.logs.first.id;
    for (var i = 0; i < 3; i++) {
      ds.tick();
    }
    expect(ds.current.logs, hasLength(6));
    ds.tick();
    expect(ds.current.logs, hasLength(7));
    expect(ds.current.logs.first.id, greaterThan(firstId));
    expect(ds.current.logs.first.time, '09:05:07');
  });

  test('bagian yang tidak berubah dipertahankan (dasar select Riverpod)', () {
    final ds = make();
    final before = ds.current;
    ds.tick(); // tick ke-1: ganjil, tidak ada grafik/log baru
    final after = ds.current;
    expect(identical(after.logs, before.logs), isTrue);
    expect(identical(after.traffic, before.traffic), isTrue);
    expect(identical(after.bigBars, before.bigBars), isTrue);
    expect(identical(after.threats, before.threats), isFalse);
    ds.tick(); // tick ke-2: grafik berubah, log tetap
    expect(identical(ds.current.traffic, after.traffic), isFalse);
    expect(identical(ds.current.logs, after.logs), isTrue);
  });

  test('jeda menghentikan data dan setLive mengirim potret baru', () async {
    final ds = make();
    final received = <ThreatSnapshot>[];
    final sub = ds.snapshots.listen(received.add);
    ds.setLive(false);
    final frozen = ds.current;
    ds.tick();
    ds.tick();
    expect(identical(ds.current, frozen), isTrue);
    ds.setLive(false); // tidak berubah -> tidak ada event ganda
    ds.setLive(true);
    await Future<void>.delayed(Duration.zero);
    expect(received.map((e) => e.live), [false, true]);
    await sub.cancel();
    ds.dispose();
  });

  test('scanStep menambah serangan, node, dan log waspada di depan', () {
    final ds = make();
    final before = ds.current;
    ds.scanStep();
    final s = ds.current;
    expect(s.stats.attacks, greaterThanOrEqualTo(before.stats.attacks + 40));
    expect(s.stats.nodeCount, before.stats.nodeCount + 2);
    expect(s.logs.first.level, LogLevel.waspada);
    expect(s.logs.first.msg, contains('Scan'));
    expect(s.logs.length, lessThanOrEqualTo(8));
  });

  test('start memakai Timer dan dispose menutup stream', () async {
    final ds = SimulatedDataSource(
        random: Random(3), tickInterval: const Duration(milliseconds: 5));
    final first = ds.snapshots.first;
    ds.start();
    final s = await first.timeout(const Duration(seconds: 2));
    expect(s.stats.attacks, greaterThan(132449));
    ds.dispose();
    ds.tick(); // setelah dispose tidak boleh melempar
  });
}
