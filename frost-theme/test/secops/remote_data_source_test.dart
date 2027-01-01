import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/data/remote_data_source.dart';
import 'package:frost_theme/secops/data/simulated_data_source.dart';

RemoteDataSource make() => RemoteDataSource(
      Uri.parse('ws://localhost:0/stream'),
      initial: SimulatedDataSource(random: Random(1)).current,
    );

void main() {
  test('pesan parsial hanya mengubah field yang dikirim', () {
    final ds = make();
    final before = ds.current;
    ds.handleMessage(jsonEncode({
      'stats': {'attacks': 5, 'gauge': 70},
    }));
    final s = ds.current;
    expect(s.stats.attacks, 5);
    expect(s.stats.gauge, 70);
    expect(s.stats.blocked, before.stats.blocked);
    expect(identical(s.threats, before.threats), isTrue);
    ds.dispose();
  });

  test('daftar bernama dan angka diganti penuh', () {
    final ds = make();
    ds.handleMessage(jsonEncode({
      'threats': [
        {'name': 'DDoS', 'val': 12}
      ],
      'traffic': [1, 2, 3],
    }));
    expect(ds.current.threats.single.name, 'DDoS');
    expect(ds.current.threats.single.val, 12.0);
    expect(ds.current.traffic, [1.0, 2.0, 3.0]);
    ds.dispose();
  });

  test('log ditambahkan di depan, id duplikat dibuang, maksimal 8', () {
    final ds = make();
    final existing = ds.current.logs.first.id;
    ds.handleMessage(jsonEncode({
      'logs': [
        {'id': existing, 'time': '10:00:00', 'level': 'aman', 'msg': 'duplikat'},
        {'id': 1001, 'time': '10:00:01', 'level': 'blokir', 'msg': 'baru'},
        {'id': 1002, 'level': 'tidak-ada', 'msg': 'level asing'},
      ],
    }));
    final logs = ds.current.logs;
    expect(logs.where((l) => l.msg == 'duplikat'), isEmpty);
    expect(logs.first.id, 1001);
    expect(logs.first.level, LogLevel.blokir);
    expect(logs[1].level, LogLevel.info); // level asing -> info
    expect(logs.length, lessThanOrEqualTo(8));
    ds.dispose();
  });

  test('pesan rusak atau berbentuk salah diabaikan', () {
    final ds = make();
    final before = ds.current;
    ds.handleMessage('bukan json');
    ds.handleMessage('[1,2,3]');
    ds.handleMessage(jsonEncode({
      'threats': [
        {'name': 'x'}
      ]
    }));
    expect(identical(ds.current, before), isTrue);
    ds.dispose();
  });

  test('saat dijeda, data baru dibuang', () {
    final ds = make();
    ds.setLive(false);
    final frozen = ds.current;
    ds.handleMessage(jsonEncode({
      'stats': {'attacks': 1}
    }));
    expect(identical(ds.current, frozen), isTrue);
    ds.setLive(true);
    ds.handleMessage(jsonEncode({
      'stats': {'attacks': 1}
    }));
    expect(ds.current.stats.attacks, 1);
    ds.dispose();
  });

  test('potret baru dikirim ke stream', () async {
    final ds = make();
    final next = ds.snapshots.first;
    ds.handleMessage(jsonEncode({
      'stats': {'nodeCount': 99}
    }));
    expect((await next).stats.nodeCount, 99);
    ds.dispose();
  });
}
