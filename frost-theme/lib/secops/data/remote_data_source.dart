import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';
import 'simulated_data_source.dart' show nowHms;
import 'threat_data_source.dart';

/// Implementasi WebSocket. Server mengirim pesan JSON; tiap pesan boleh berisi
/// sebagian field saja (yang tidak ada dipertahankan dari potret sebelumnya).
///
/// Kontrak pesan (semua field opsional):
/// ```json
/// {
///   "stats":     {"attacks":1,"perMin":1,"blocked":1,"activeIps":1,
///                 "accuracy":99.7,"gauge":87,"nodeCount":26},
///   "threats":   [{"name":"Phishing","val":61}],
///   "countries": [{"name":"USA","val":95}],
///   "traffic":   [38, 52],
///   "bigBars":   [..], "smallBars": [..],
///   "donut":     [52, 31, 17], "pie": [46, 34, 20],
///   "logs":      [{"id":1,"time":"11:29:00","level":"blokir","msg":"..."}]
/// }
/// ```
/// `logs` bersifat menambah (entri baru di depan, maksimal 8, id duplikat dibuang).
/// Pesan tak valid diabaikan; koneksi putus otomatis disambung ulang dengan
/// backoff eksponensial.
class RemoteDataSource implements ThreatDataSource {
  RemoteDataSource(
    this.uri, {
    ThreatSnapshot? initial,
    WebSocketChannel Function(Uri uri)? connector,
    this.maxBackoff = const Duration(seconds: 30),
  })  : _connector = connector ?? WebSocketChannel.connect,
        _state = initial ?? _empty;

  final Uri uri;
  final Duration maxBackoff;
  final WebSocketChannel Function(Uri uri) _connector;

  final _controller = StreamController<ThreatSnapshot>.broadcast();
  ThreatSnapshot _state;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  int _attempt = 0;
  bool _started = false;
  bool _disposed = false;

  static const _empty = ThreatSnapshot(
    live: true,
    stats: Stats(
        attacks: 0,
        perMin: 0,
        blocked: 0,
        activeIps: 0,
        accuracy: 0,
        gauge: 0,
        nodeCount: 0),
    threats: [],
    countries: [],
    traffic: [],
    bigBars: [],
    smallBars: [],
    donut: [0, 0, 0],
    pie: [0, 0, 0],
    logs: [],
  );

  @override
  ThreatSnapshot get current => _state;

  @override
  Stream<ThreatSnapshot> get snapshots => _controller.stream;

  @override
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _connect();
  }

  void _connect() {
    if (_disposed) return;
    try {
      final ch = _connector(uri);
      _channel = ch;
      _sub = ch.stream.listen(
        (raw) {
          _attempt = 0;
          if (raw is String) handleMessage(raw);
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _sub?.cancel();
    _sub = null;
    _channel = null;
    final secs = (1 << _attempt.clamp(0, 5));
    _attempt++;
    var delay = Duration(seconds: secs);
    if (delay > maxBackoff) delay = maxBackoff;
    _retry?.cancel();
    _retry = Timer(delay, _connect);
  }

  /// Publik agar bisa dites tanpa koneksi sungguhan.
  void handleMessage(String raw) {
    if (!_state.live) return; // dijeda: buang data baru
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    try {
      _publish(_merge(_state, decoded));
    } catch (_) {
      // Bentuk pesan salah: abaikan, jangan merusak potret terakhir.
    }
  }

  ThreatSnapshot _merge(ThreatSnapshot s, Map<String, dynamic> m) {
    List<double>? nums(String k) => (m[k] as List?)
        ?.map((e) => (e as num).toDouble())
        .toList(growable: false);
    List<NamedVal>? named(String k) => (m[k] as List?)
        ?.map((e) => NamedVal(
            (e as Map)['name'] as String, (e['val'] as num).toDouble()))
        .toList(growable: false);

    var stats = s.stats;
    final st = m['stats'];
    if (st is Map<String, dynamic>) {
      stats = stats.copyWith(
        attacks: (st['attacks'] as num?)?.toInt(),
        perMin: (st['perMin'] as num?)?.toDouble(),
        blocked: (st['blocked'] as num?)?.toInt(),
        activeIps: (st['activeIps'] as num?)?.toDouble(),
        accuracy: (st['accuracy'] as num?)?.toDouble(),
        gauge: (st['gauge'] as num?)?.toDouble(),
        nodeCount: (st['nodeCount'] as num?)?.toInt(),
      );
    }

    var logs = s.logs;
    final rawLogs = m['logs'];
    if (rawLogs is List && rawLogs.isNotEmpty) {
      final seen = {for (final l in logs) l.id};
      final fresh = <LogEntry>[];
      for (final e in rawLogs) {
        final map = e as Map<String, dynamic>;
        final id = (map['id'] as num).toInt();
        if (seen.contains(id)) continue;
        fresh.add(LogEntry(
          id,
          (map['time'] as String?) ?? nowHms(),
          LogLevel.values.firstWhere(
            (v) => v.name == map['level'],
            orElse: () => LogLevel.info,
          ),
          map['msg'] as String,
        ));
      }
      if (fresh.isNotEmpty) logs = [...fresh, ...logs].take(8).toList();
    }

    return s.copyWith(
      flows: (m['flows'] as List?)?.map((e) {
        final f = (e as List).map((v) => (v as num).toDouble()).toList();
        return (f[0], f[1], f[2], f[3]);
      }).toList(growable: false),
      stats: stats,
      threats: named('threats'),
      countries: named('countries'),
      traffic: nums('traffic'),
      bigBars: nums('bigBars'),
      smallBars: nums('smallBars'),
      donut: nums('donut'),
      pie: nums('pie'),
      logs: logs,
    );
  }

  void _publish(ThreatSnapshot s) {
    _state = s;
    if (!_controller.isClosed) _controller.add(s);
  }

  @override
  void setLive(bool live) {
    if (_state.live == live) return;
    _publish(_state.copyWith(live: live));
  }

  @override
  Future<void> refresh() async {
    if (_disposed || !_started) return;
    // Sambung ulang agar server mengirim potret baru; tunggu pesan pertama
    // (maksimal 4 detik) supaya indikator tarik-untuk-segarkan berhenti wajar.
    _retry?.cancel();
    _attempt = 0;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
    final first = _controller.stream.first.timeout(
      const Duration(seconds: 4),
      onTimeout: () => _state,
    );
    _connect();
    await first;
  }

  @override
  void scanStep() {
    // Server yang menentukan data; scan lokal tidak mengubah apa pun.
    // Tambahkan `_channel?.sink.add(...)` bila backend menyediakan perintah scan.
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _controller.close();
  }
}
