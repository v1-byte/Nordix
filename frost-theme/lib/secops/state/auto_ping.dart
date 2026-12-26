import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const pingHost = '1.1.1.1';

/// Hasil auto ping. [ms] null = paket terakhir tidak dibalas.
class PingState {
  final bool on;
  final int sent, ok;
  final double? ms;
  const PingState({this.on = false, this.sent = 0, this.ok = 0, this.ms});

  String get label => sent == 0
      ? 'PING $pingHost …'
      : 'PING $pingHost · ${ms == null ? 'tidak dibalas' : '${ms!.round()} ms'} · $ok/$sent';
}

final autoPingProvider = NotifierProvider<AutoPing, PingState>(AutoPing.new);

/// Ping sistem berulang tiap 2 detik, dipakai bersama oleh terminal dan globe.
class AutoPing extends Notifier<PingState> {
  Timer? _timer;
  bool _busy = false;
  int _run = 0;

  @override
  PingState build() {
    final life = AppLifecycleListener(onHide: stop);
    ref.onDispose(() {
      _timer?.cancel();
      life.dispose();
    });
    return const PingState();
  }

  void start() {
    if (state.on) return;
    _run++;
    _busy = false;
    state = const PingState(on: true);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _once());
    _once();
  }

  void stop() {
    if (!state.on) return;
    _timer?.cancel();
    _run++;
    state = PingState(sent: state.sent, ok: state.ok, ms: state.ms);
  }

  Future<void> _once() async {
    if (_busy) return;
    _busy = true;
    final run = _run;
    double? ms;
    try {
      final r = await Process.run('/system/bin/ping', ['-c', '1', '-W', '3', pingHost])
          .timeout(const Duration(seconds: 5));
      final m = RegExp(r'time=([\d.]+)').firstMatch('${r.stdout}');
      if (r.exitCode == 0 && m != null) ms = double.parse(m.group(1)!);
    } catch (_) {
      // dihitung sebagai tidak dibalas
    }
    if (run != _run) return;
    _busy = false;
    state = PingState(on: true, sent: state.sent + 1, ok: state.ok + (ms == null ? 0 : 1), ms: ms);
  }
}
