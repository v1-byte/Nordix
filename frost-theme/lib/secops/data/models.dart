import 'package:flutter/foundation.dart';

enum LogLevel { blokir, waspada, aman, info }

@immutable
class LogEntry {
  final int id;
  final String time;
  final LogLevel level;
  final String msg;
  const LogEntry(this.id, this.time, this.level, this.msg);
}

@immutable
class NamedVal {
  final String name;
  final double val;
  const NamedVal(this.name, this.val);
}

/// Angka ringkas (panel ANGKA, overlay peta, perintah `status`).
@immutable
class Stats {
  final int attacks;
  final double perMin;
  final int blocked;
  final double activeIps;
  final double accuracy;
  final double gauge;
  final int nodeCount;
  const Stats({
    required this.attacks,
    required this.perMin,
    required this.blocked,
    required this.activeIps,
    required this.accuracy,
    required this.gauge,
    required this.nodeCount,
  });

  Stats copyWith({
    int? attacks,
    double? perMin,
    int? blocked,
    double? activeIps,
    double? accuracy,
    double? gauge,
    int? nodeCount,
  }) =>
      Stats(
        attacks: attacks ?? this.attacks,
        perMin: perMin ?? this.perMin,
        blocked: blocked ?? this.blocked,
        activeIps: activeIps ?? this.activeIps,
        accuracy: accuracy ?? this.accuracy,
        gauge: gauge ?? this.gauge,
        nodeCount: nodeCount ?? this.nodeCount,
      );
}

/// Potret data lengkap pada satu waktu. Tidak dapat diubah; bagian yang tidak
/// berubah dipertahankan sebagai objek yang sama sehingga `select` di Riverpod
/// hanya membangun ulang panel yang datanya benar-benar berganti.
@immutable
class ThreatSnapshot {
  final bool live;
  final Stats stats;
  final List<NamedVal> threats;
  final List<NamedVal> countries;
  final List<double> traffic;
  final List<double> bigBars;
  final List<double> smallBars;
  final List<double> donut;
  final List<double> pie;
  final List<LogEntry> logs;

  /// Arus nyata (latAsal, lngAsal, latTujuan, lngTujuan). Kosong = animasi ilustrasi.
  final List<(double, double, double, double)> flows;

  const ThreatSnapshot({
    required this.live,
    required this.stats,
    required this.threats,
    required this.countries,
    required this.traffic,
    required this.bigBars,
    required this.smallBars,
    required this.donut,
    required this.pie,
    required this.logs,
    this.flows = const [],
  });

  double get avgGbps => traffic.isEmpty
      ? 0
      : traffic.reduce((a, b) => a + b) / traffic.length / 9;

  ThreatSnapshot copyWith({
    bool? live,
    Stats? stats,
    List<NamedVal>? threats,
    List<NamedVal>? countries,
    List<double>? traffic,
    List<double>? bigBars,
    List<double>? smallBars,
    List<double>? donut,
    List<double>? pie,
    List<LogEntry>? logs,
    List<(double, double, double, double)>? flows,
  }) =>
      ThreatSnapshot(
        live: live ?? this.live,
        stats: stats ?? this.stats,
        threats: threats ?? this.threats,
        countries: countries ?? this.countries,
        traffic: traffic ?? this.traffic,
        bigBars: bigBars ?? this.bigBars,
        smallBars: smallBars ?? this.smallBars,
        donut: donut ?? this.donut,
        pie: pie ?? this.pie,
        logs: logs ?? this.logs,
        flows: flows ?? this.flows,
      );
}
