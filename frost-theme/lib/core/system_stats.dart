import 'dart:async';

import 'native_bridge.dart';

/// Satu bacaan status perangkat. Nilai null = tidak tersedia di perangkat ini.
class SystemSnapshot {
  const SystemSnapshot({
    this.cpu,
    this.ram,
    this.storage,
    this.battery,
    this.charging = false,
    this.netBps,
    this.ramTotal,
    this.storageTotal,
    this.batteryTemp,
    this.cpuGhz,
  });

  final double? cpu; // 0..1
  final double? ram; // 0..1
  final double? storage; // 0..1
  final double? battery; // 0..1
  final bool charging;
  final double? netBps; // byte per detik (unduh + unggah)
  final double? ramTotal; // byte
  final double? storageTotal; // byte
  final double? batteryTemp; // derajat Celsius
  final double? cpuGhz; // clock tertinggi antar inti, GHz (sering tidak terbaca)
}

/// Polling status perangkat tiap 2 detik selama ada yang mendengarkan.
class SystemStatsService {
  SystemStatsService._() {
    _c = StreamController<SystemSnapshot>.broadcast(onListen: _start, onCancel: _stopIfIdle);
  }
  static final SystemStatsService instance = SystemStatsService._();

  late final StreamController<SystemSnapshot> _c;
  Timer? _timer;
  SystemSnapshot? last;
  int? _pTotal, _pIdle, _pNet;
  DateTime? _pAt;

  Stream<SystemSnapshot> get stream => _c.stream;

  void _start() {
    _poll();
    _timer ??= Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  void _stopIfIdle() {
    if (_c.hasListener) return;
    _timer?.cancel();
    _timer = null;
    _pTotal = _pIdle = _pNet = null;
    _pAt = null;
  }

  Future<void> _poll() async {
    try {
      final m = await NativeBridge.systemStats();
      final now = DateTime.now();

      double? cpu;
      final total = (m['cpuTotal'] as num?)?.toInt();
      final idle = (m['cpuIdle'] as num?)?.toInt();
      if (total != null && idle != null && _pTotal != null && _pIdle != null) {
        final dt = total - _pTotal!;
        final di = idle - _pIdle!;
        if (dt > 0) cpu = (1 - di / dt).clamp(0.0, 1.0);
      }
      _pTotal = total;
      _pIdle = idle;

      double? net;
      final bytes = (m['netBytes'] as num?)?.toInt();
      if (bytes != null && _pNet != null && _pAt != null) {
        final secs = now.difference(_pAt!).inMilliseconds / 1000.0;
        if (secs > 0 && bytes >= _pNet!) net = (bytes - _pNet!) / secs;
      }
      _pNet = bytes;
      _pAt = now;

      final snap = SystemSnapshot(
        cpu: cpu ?? last?.cpu,
        ram: (m['ram'] as num?)?.toDouble(),
        storage: (m['storage'] as num?)?.toDouble(),
        battery: (m['battery'] as num?)?.toDouble(),
        charging: (m['charging'] as bool?) ?? false,
        netBps: net ?? last?.netBps,
        ramTotal: (m['ramTotal'] as num?)?.toDouble(),
        storageTotal: (m['storageTotal'] as num?)?.toDouble(),
        batteryTemp: (m['batteryTemp'] as num?)?.toDouble(),
        cpuGhz: (m['cpuGhz'] as num?)?.toDouble(),
      );
      last = snap;
      if (!_c.isClosed) _c.add(snap);
    } catch (_) {
      // Di luar Android (mis. tes/desktop) tidak ada saluran native: abaikan.
    }
  }
}
