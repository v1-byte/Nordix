import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/alert_notifier.dart';
import '../core/threat_level.dart';
import 'providers.dart';
import 'ui_state.dart';

/// Jarak minimum antar peringatan, agar status yang naik-turun tidak membanjiri.
const kAlertCooldown = Duration(minutes: 2);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Apakah aplikasi sedang di layar. Di foreground cukup snackbar di dalam
/// aplikasi; di background dipakai notifikasi sistem. Ditimpa di test.
final appForegroundProvider = Provider<bool Function()>(
    (ref) => () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

final alertNotifierProvider = Provider<AlertNotifier>((ref) => NoopAlertNotifier());

/// Status ancaman saat ini (dengan histeresis, lihat `core/threat_level.dart`).
class ThreatLevelNotifier extends Notifier<ThreatLevel> {
  @override
  ThreatLevel build() {
    ref.listen<double>(statsProvider.select((s) => s.gauge), (_, g) {
      state = nextLevel(state, g);
    });
    return levelFor(ref.read(statsProvider).gauge);
  }
}

final threatLevelProvider =
    NotifierProvider<ThreatLevelNotifier, ThreatLevel>(ThreatLevelNotifier.new);

class AlertEvent {
  final int id;
  final double score;
  final DateTime at;
  const AlertEvent(this.id, this.score, this.at);
}

/// Memancarkan [AlertEvent] tiap status BERUBAH menjadi tinggi (bukan saat
/// aplikasi baru dibuka dengan status yang sudah tinggi). Menghormati saklar
/// pengguna dan [kAlertCooldown].
class AlertsNotifier extends Notifier<AlertEvent?> {
  DateTime? _last;
  int _seq = 0;

  @override
  AlertEvent? build() {
    ref.listen<ThreatLevel>(threatLevelProvider, (prev, next) {
      if (next == ThreatLevel.tinggi && prev != ThreatLevel.tinggi) _fire();
    });
    return null;
  }

  void _fire() {
    if (!ref.read(alertsEnabledProvider)) return;
    final now = ref.read(clockProvider)();
    final last = _last;
    if (last != null && now.difference(last) < kAlertCooldown) return;
    _last = now;
    final score = ref.read(statsProvider).gauge;
    state = AlertEvent(++_seq, score, now);
    if (!ref.read(appForegroundProvider)()) {
      unawaited(ref.read(alertNotifierProvider).showHighThreat(score: score.round()));
    }
  }
}

final alertEventProvider = NotifierProvider<AlertsNotifier, AlertEvent?>(AlertsNotifier.new);
