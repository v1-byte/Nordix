import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/frost_data_source.dart';
import '../data/models.dart';
import '../data/remote_data_source.dart';
import '../data/simulated_data_source.dart';
import '../data/threat_data_source.dart';

/// Pilih sumber data saat build:
///   flutter run --dart-define=FORGE_WS_URL=wss://host/stream
/// Tanpa nilai itu, dipakai simulator.
const _wsUrl = String.fromEnvironment('FORGE_WS_URL');

/// Satu-satunya tempat sumber data dibuat. Di test, timpa dengan override.
final dataSourceProvider = Provider<ThreatDataSource>((ref) {
  // Dibungkus FrostDataSource: trafik & log memuat data nyata perangkat/terminal.
  final ThreatDataSource ds = FrostDataSource(_wsUrl.isEmpty
      ? SimulatedDataSource()
      : RemoteDataSource(Uri.parse(_wsUrl), initial: SimulatedDataSource().current));
  ref.onDispose(ds.dispose);
  ds.start();
  return ds;
});

class SnapshotNotifier extends Notifier<ThreatSnapshot> {
  @override
  ThreatSnapshot build() {
    final ds = ref.watch(dataSourceProvider);
    final sub = ds.snapshots.listen((s) => state = s);
    ref.onDispose(sub.cancel);
    return ds.current;
  }
}

/// Potret penuh. Jangan di-`watch` utuh dari widget; pakai provider turunan
/// di bawah supaya rebuild hanya terjadi saat bagian terkait berubah.
final snapshotProvider =
    NotifierProvider<SnapshotNotifier, ThreatSnapshot>(SnapshotNotifier.new);

final liveProvider = Provider<bool>((ref) => ref.watch(snapshotProvider.select((s) => s.live)));
final statsProvider = Provider<Stats>((ref) => ref.watch(snapshotProvider.select((s) => s.stats)));
final threatsProvider =
    Provider<List<NamedVal>>((ref) => ref.watch(snapshotProvider.select((s) => s.threats)));
final countriesProvider =
    Provider<List<NamedVal>>((ref) => ref.watch(snapshotProvider.select((s) => s.countries)));
final trafficProvider =
    Provider<List<double>>((ref) => ref.watch(snapshotProvider.select((s) => s.traffic)));
final bigBarsProvider =
    Provider<List<double>>((ref) => ref.watch(snapshotProvider.select((s) => s.bigBars)));
final smallBarsProvider =
    Provider<List<double>>((ref) => ref.watch(snapshotProvider.select((s) => s.smallBars)));
final donutProvider =
    Provider<List<double>>((ref) => ref.watch(snapshotProvider.select((s) => s.donut)));
final pieProvider =
    Provider<List<double>>((ref) => ref.watch(snapshotProvider.select((s) => s.pie)));
final logsProvider =
    Provider<List<LogEntry>>((ref) => ref.watch(snapshotProvider.select((s) => s.logs)));
