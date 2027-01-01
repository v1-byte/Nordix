import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/simulated_data_source.dart';
import 'package:frost_theme/secops/state/providers.dart';
import 'package:frost_theme/secops/state/ui_state.dart';

Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  late SimulatedDataSource ds;
  late ProviderContainer container;

  setUp(() {
    ds = SimulatedDataSource(random: Random(5));
    container = ProviderContainer(
      overrides: [dataSourceProvider.overrideWithValue(ds)],
    );
  });

  tearDown(() {
    container.dispose();
    ds.dispose();
  });

  test('provider per-panel hanya memberi tahu saat bagiannya berubah', () async {
    var logs = 0, traffic = 0, stats = 0;
    container.listen(logsProvider, (_, __) => logs++);
    container.listen(trafficProvider, (_, __) => traffic++);
    container.listen(statsProvider, (_, __) => stats++);

    for (var i = 0; i < 4; i++) {
      ds.tick();
      await pump();
    }
    expect(stats, 4); // angka berubah tiap tick
    expect(traffic, 2); // tiap 2 tick
    expect(logs, 1); // tiap 4 tick
  });

  test('jeda tercermin di liveProvider', () async {
    expect(container.read(liveProvider), isTrue);
    container.listen(liveProvider, (_, __) {});
    ds.setLive(false);
    await pump();
    expect(container.read(liveProvider), isFalse);
  });

  group('PanelsNotifier', () {
    test('semua panel dan kolom awalnya terbuka', () {
      final p = container.read(panelsProvider);
      expect(p.wilayah && p.grafik && p.terminal, isTrue);
      expect(p.columns.keys, columnKeys.map((c) => c.$1));
      expect(p.columns.values.every((v) => v), isTrue);
    });

    test('menutup satu kolom tidak mengubah yang lain', () {
      container.read(panelsProvider.notifier).setColumn('log', false);
      final p = container.read(panelsProvider);
      expect(p.columns['log'], isFalse);
      expect(p.columns['gauge'], isTrue);
      container.read(panelsProvider.notifier).setTerminal(false);
      expect(container.read(panelsProvider).terminal, isFalse);
      expect(container.read(panelsProvider).columns['log'], isFalse);
    });
  });

  group('MapViewNotifier', () {
    test('zoom dibulatkan 1 desimal dan dibatasi 0,6–3,0', () {
      final n = container.read(mapViewProvider.notifier);
      n.zoomBy(0.3);
      expect(container.read(mapViewProvider).zoom, 1.3);
      n.zoomBy(100);
      expect(container.read(mapViewProvider).zoom, 3.0);
      n.zoomBy(-100);
      expect(container.read(mapViewProvider).zoom, 0.6);
    });

    test('viewSeq naik tiap permintaan; reset mengembalikan zoom 1', () {
      final n = container.read(mapViewProvider.notifier);
      n.zoomBy(0.3);
      n.zoomBy(0.3);
      expect(container.read(mapViewProvider).viewSeq, 2);
      expect(container.read(mapViewProvider).reset, isFalse);
      n.resetView();
      final v = container.read(mapViewProvider);
      expect(v.zoom, 1);
      expect(v.reset, isTrue);
      expect(v.viewSeq, 3);
    });
  });
}
