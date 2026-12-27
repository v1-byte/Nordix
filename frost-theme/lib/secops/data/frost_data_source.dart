// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';

import 'package:flutter/painting.dart' show Color;

import '../../core/system_stats.dart';
import '../core/palette.dart';
import '../core/terminal_engine.dart';
import 'models.dart';
import 'simulated_data_source.dart' show nowHms;
import 'threat_data_source.dart';

/// Peristiwa nyata dari terminal/engine Frost yang ditampilkan di log SEC-OPS.
class FrostEvent {
  const FrostEvent(this.level, this.msg);
  final LogLevel level;
  final String msg;
}

/// Pintu tunggal peristiwa terminal -> SEC-OPS. Shell Linux, jembatan `forge`,
/// dan pemasangan rootfs memanggil [emit]; [FrostDataSource] menampilkannya.
class FrostEvents {
  FrostEvents._();
  static final FrostEvents instance = FrostEvents._();

  final _c = StreamController<FrostEvent>.broadcast();
  Stream<FrostEvent> get stream => _c.stream;

  void emit(LogLevel level, String msg) {
    if (!_c.isClosed) _c.add(FrostEvent(level, msg));
  }
}

/// Membungkus sumber data mana pun (simulator / WebSocket) dan menimpa bagian
/// yang punya padanan nyata di perangkat:
///  - grafik **Trafik**: titik terbaru = throughput jaringan perangkat
///    (Mbps x 10, dibatasi 2..100),
///  - **Log**: peristiwa terminal/engine (shell mulai/berhenti, perintah `forge`,
///    pemasangan rootfs) dan peringatan perangkat (CPU > 90%, RAM > 92%,
///    baterai < 15% tidak mengisi) tampil di atas log bawaan.
/// Selebihnya (peta, ancaman, hitungan serangan) tetap dari sumber dalam.
class FrostDataSource implements ThreatDataSource {
  FrostDataSource(
    this._inner, {
    Stream<SystemSnapshot>? system,
    Stream<FrostEvent>? events,
    DateTime Function()? clock,
  })  : _systemStream = system ?? SystemStatsService.instance.stream,
        _eventStream = events ?? FrostEvents.instance.stream,
        _clock = clock ?? DateTime.now;

  final ThreatDataSource _inner;
  final Stream<SystemSnapshot> _systemStream;
  final Stream<FrostEvent> _eventStream;
  final DateTime Function() _clock;

  final _controller = StreamController<ThreatSnapshot>.broadcast();
  final _events = <LogEntry>[]; // terbaru di indeks 0, maks. 6
  final _subs = <StreamSubscription<Object?>>[];
  SystemSnapshot? _sys;
  ThreatSnapshot? _base;
  int _id = 0;
  bool _started = false;
  DateTime? _cpuAlert, _ramAlert, _batAlert;

  static const _maxEvents = 6;

  @override
  ThreatSnapshot get current => _apply(_inner.current);

  @override
  Stream<ThreatSnapshot> get snapshots => _controller.stream;

  @override
  void start() {
    if (_started) return;
    _started = true;
    _subs.add(_inner.snapshots.listen((s) {
      _base = s;
      _controller.add(_apply(s));
    }));
    _subs.add(_systemStream.listen(_onSystem));
    _subs.add(_eventStream.listen((e) {
      _add(e.level, e.msg);
      _republish();
    }));
    _inner.start();
  }

  void _onSystem(SystemSnapshot s) {
    _sys = s;
    final now = _clock();
    bool due(DateTime? t) => t == null || now.difference(t) > const Duration(seconds: 30);
    if ((s.cpu ?? 0) > .9 && due(_cpuAlert)) {
      _cpuAlert = now;
      _add(LogLevel.waspada, 'CPU perangkat ${(s.cpu! * 100).round()}%');
    }
    if ((s.ram ?? 0) > .92 && due(_ramAlert)) {
      _ramAlert = now;
      _add(LogLevel.waspada, 'RAM perangkat ${(s.ram! * 100).round()}%');
    }
    if ((s.battery ?? 1) < .15 && !s.charging && due(_batAlert)) {
      _batAlert = now;
      _add(LogLevel.waspada, 'Baterai ${(s.battery! * 100).round()}% — hubungkan pengisi daya');
    }
  }

  void _add(LogLevel level, String msg) {
    _events.insert(0, LogEntry(--_id, nowHms(_clock()), level, msg));
    if (_events.length > _maxEvents) _events.removeLast();
  }

  void _republish() {
    final b = _base ?? _inner.current;
    if (b.live) _controller.add(_apply(b));
  }

  ThreatSnapshot _apply(ThreatSnapshot s) {
    var traffic = s.traffic;
    final bps = _sys?.netBps;
    if (bps != null && traffic.isNotEmpty) {
      final v = (bps * 8 / 1e6 * 10).clamp(2.0, 100.0).toDouble();
      traffic = [...traffic.sublist(0, traffic.length - 1), v];
    }
    final logs = _events.isEmpty ? s.logs : [..._events, ...s.logs].take(s.logs.isEmpty ? _maxEvents : s.logs.length).toList();
    if (identical(traffic, s.traffic) && identical(logs, s.logs)) return s;
    return s.copyWith(traffic: traffic, logs: logs);
  }

  @override
  void setLive(bool live) => _inner.setLive(live);

  @override
  void scanStep() => _inner.scanStep();

  @override
  Future<void> refresh() => _inner.refresh();

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _inner.dispose();
    _controller.close();
  }
}

/// Baris untuk perintah `sys` (konsol SEC-OPS dan `forge sys` di shell Linux).
List<Line> deviceStatusLines(SystemSnapshot? s) {
  if (s == null) {
    return [
      [Seg('data perangkat belum tersedia (hanya ada di Android)', P.dim)]
    ];
  }
  String pct(double? v) => v == null ? 'n/a' : '${(v * 100).round()}%';
  String mbps(double? v) => v == null ? 'n/a' : '${(v * 8 / 1e6).toStringAsFixed(2)} Mbps';
  Line row(String k, String v, [Color? c]) => [Seg('${k.padRight(11)}: ', P.dim), Seg(v, c ?? P.ink)];
  return [
    [Seg('── PERANGKAT (NYATA) ──', P.cyan)],
    row('CPU', pct(s.cpu), P.orange),
    row('RAM', pct(s.ram), P.orange),
    row('Penyimpanan', pct(s.storage)),
    row('Baterai', '${pct(s.battery)}${s.charging ? ' (mengisi)' : ''}', P.green),
    row('Jaringan', mbps(s.netBps), P.cyan),
  ];
}
