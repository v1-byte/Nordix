import 'dart:async';
import 'dart:math';

import 'models.dart';
import 'threat_data_source.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String nowHms([DateTime? d]) {
  d ??= DateTime.now();
  return '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
}

const _logPool = <(LogLevel, String)>[
  (LogLevel.info, 'Sinkronisasi intelijen ancaman OK'),
  (LogLevel.info, 'Node Indonesia: latensi 12 ms'),
  (LogLevel.waspada, 'Lonjakan trafik dari node Eropa'),
  (LogLevel.aman, 'Pindai malware selesai — bersih'),
  (LogLevel.blokir, 'IP 45.133.x.x diblokir — brute force SSH'),
  (LogLevel.blokir, 'DDoS 2,4 Gbps diredam di edge'),
  (LogLevel.waspada, 'Login mencurigakan dari IP baru'),
  (LogLevel.aman, 'Sertifikat TLS valid 89 hari lagi'),
  (LogLevel.blokir, 'Payload SQLi ditolak WAF'),
  (LogLevel.info, 'Aturan firewall #128 diperbarui'),
];

/// Implementasi simulasi. `random` dan `clock` bisa disuntik agar unit test
/// deterministik; `tickInterval` bisa diganti atau `tick()` dipanggil manual.
class SimulatedDataSource implements ThreatDataSource {
  SimulatedDataSource({
    Random? random,
    DateTime Function()? clock,
    this.tickInterval = const Duration(milliseconds: 1200),
  })  : _rnd = random ?? Random(),
        _clock = clock ?? DateTime.now {
    _state = _initial();
  }

  final Random _rnd;
  final DateTime Function() _clock;
  final Duration tickInterval;

  final _controller = StreamController<ThreatSnapshot>.broadcast();
  Timer? _timer;
  int _tick = 0;
  int _logId = 0;
  late ThreatSnapshot _state;

  double _jitter(double v, double amp, double lo, double hi) =>
      (v + (_rnd.nextDouble() * 2 - 1) * amp).clamp(lo, hi).toDouble();

  ThreatSnapshot _initial() => ThreatSnapshot(
        live: true,
        stats: const Stats(
          attacks: 132449,
          perMin: 374,
          blocked: 100018,
          activeIps: 1924,
          accuracy: 99.7,
          gauge: 87,
          nodeCount: 26,
        ),
        threats: const [
          NamedVal('Phishing', 61),
          NamedVal('DDoS', 53),
          NamedVal('Malware', 46),
          NamedVal('Ransomware', 60),
          NamedVal('Brute force', 21),
        ],
        countries: const [
          NamedVal('USA', 95),
          NamedVal('Indonesia', 92),
          NamedVal('Singapura', 90),
          NamedVal('India', 88),
          NamedVal('Australia', 81),
        ],
        traffic: const [38, 52, 44, 61, 35, 48, 55, 29, 42, 56],
        bigBars: List.generate(
            18, (c) => 30 + _rnd.nextDouble() * 55 + (c % 5 == 3 ? 18 : 0)),
        smallBars: List.generate(12, (_) => 22 + _rnd.nextDouble() * 68),
        donut: const [52, 31, 17],
        pie: const [46, 34, 20],
        logs: [
          LogEntry(++_logId, '11:29:00', LogLevel.info, 'Sinkronisasi intelijen ancaman OK'),
          LogEntry(++_logId, '11:29:00', LogLevel.info, 'Node Indonesia: latensi 12 ms'),
          LogEntry(++_logId, '11:29:00', LogLevel.waspada, 'Lonjakan trafik dari node Eropa'),
          LogEntry(++_logId, '11:29:00', LogLevel.aman, 'Pindai malware selesai — bersih'),
          LogEntry(++_logId, '11:28:00', LogLevel.blokir, 'DDoS 2,4 Gbps diredam di edge'),
          LogEntry(++_logId, '11:28:00', LogLevel.aman, 'Sertifikat TLS valid 89 hari lagi'),
        ],
      );

  @override
  ThreatSnapshot get current => _state;

  @override
  Stream<ThreatSnapshot> get snapshots => _controller.stream;

  @override
  void start() {
    _timer ??= Timer.periodic(tickInterval, (_) => tick());
  }

  @override
  void setLive(bool live) {
    if (_state.live == live) return;
    _publish(_state.copyWith(live: live));
  }

  LogEntry _randomLog() {
    final (lvl, msg) = _logPool[_rnd.nextInt(_logPool.length)];
    return LogEntry(++_logId, nowHms(_clock()), lvl, msg);
  }

  void _publish(ThreatSnapshot s) {
    _state = s;
    if (!_controller.isClosed) _controller.add(s);
  }

  /// Satu langkah simulasi. Publik agar test bisa memajukan waktu tanpa Timer.
  void tick({bool force = false}) {
    if (!_state.live && !force) return;
    _tick++;
    final s = _state;
    final st = s.stats;

    var next = s.copyWith(
      stats: st.copyWith(
        attacks: st.attacks + 2 + _rnd.nextInt(14),
        perMin: _jitter(st.perMin, 9, 240, 520),
        blocked: st.blocked + _rnd.nextInt(9),
        activeIps: _jitter(st.activeIps, 26, 900, 2600),
        accuracy: _jitter(st.accuracy, 0.06, 98.6, 99.9),
        gauge: _jitter(st.gauge, 3, 62, 96),
      ),
      threats: [for (final t in s.threats) NamedVal(t.name, _jitter(t.val, 2.4, 10, 96))],
      countries: [for (final c in s.countries) NamedVal(c.name, _jitter(c.val, 1.6, 40, 99))],
    );

    if (_tick % 2 == 0) {
      final a = _jitter(s.donut[0], 2.4, 38, 66);
      final b = _jitter(s.donut[1], 2, 20, 42);
      final c = _jitter(s.pie[0], 2.2, 32, 60);
      final d = _jitter(s.pie[1], 2, 22, 44);
      next = next.copyWith(
        traffic: [for (final t in s.traffic) _jitter(t, 13, 12, 92)],
        bigBars: [...s.bigBars.sublist(1), 26 + _rnd.nextDouble() * 68],
        smallBars: [...s.smallBars.sublist(1), 20 + _rnd.nextDouble() * 72],
        donut: [a, b, max(6, 100 - a - b)],
        pie: [c, d, max(6, 100 - c - d)],
      );
    }
    if (_tick % 4 == 0) {
      next = next.copyWith(
        logs: [_randomLog(), ...s.logs].take(8).toList(),
        stats: next.stats.copyWith(nodeCount: min(st.nodeCount, 34) + 1),
      );
    }
    _publish(next);
  }

  @override
  Future<void> refresh() async {
    tick(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  void scanStep() {
    final s = _state;
    final st = s.stats;
    _publish(s.copyWith(
      stats: st.copyWith(
        attacks: st.attacks + 40 + _rnd.nextInt(90),
        perMin: (st.perMin + 18).clamp(180, 640).toDouble(),
        blocked: st.blocked + _rnd.nextInt(30),
        nodeCount: min(st.nodeCount, 40) + 2,
      ),
      bigBars: [...s.bigBars.sublist(1), 62 + _rnd.nextDouble() * 38],
      smallBars: [...s.smallBars.sublist(1), 55 + _rnd.nextDouble() * 45],
      logs: [
        LogEntry(++_logId, nowHms(_clock()), LogLevel.waspada,
            'Scan: node serangan baru terdeteksi'),
        ...s.logs
      ].take(8).toList(),
    ));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _controller.close();
  }
}
