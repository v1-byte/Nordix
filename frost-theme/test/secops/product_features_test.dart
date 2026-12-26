import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/alert_notifier.dart';
import 'package:frost_theme/secops/core/threat_level.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/data/simulated_data_source.dart';
import 'package:frost_theme/secops/state/alerts.dart';
import 'package:frost_theme/secops/state/prefs.dart';
import 'package:frost_theme/secops/state/providers.dart';
import 'package:frost_theme/secops/state/ui_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeNotifier implements AlertNotifier {
  final shown = <int>[];
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> showHighThreat({required int score}) async => shown.add(score);
}

Stats statsWith(double gauge) => Stats(
    attacks: 1, perMin: 1, blocked: 1, activeIps: 1, accuracy: 99, gauge: gauge, nodeCount: 1);

Future<void> pump() => Future<void>.delayed(Duration.zero);

Future<SharedPreferences> freshPrefs([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  return SharedPreferences.getInstance();
}

ProviderContainer containerWith(SharedPreferences prefs, [List<Override> extra = const []]) =>
    ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs), ...extra]);

void main() {
  group('status ancaman (levelFor / nextLevel)', () {
    test('batas', () {
      expect(levelFor(95), ThreatLevel.aman);
      expect(levelFor(82), ThreatLevel.aman);
      expect(levelFor(81.9), ThreatLevel.waspada);
      expect(levelFor(70), ThreatLevel.waspada);
      expect(levelFor(69.9), ThreatLevel.tinggi);
    });

    test('skor 0 = belum ada data, bukan ancaman', () {
      expect(levelFor(0), ThreatLevel.aman);
    });

    test('memburuk langsung, membaik butuh margin histeresis', () {
      var l = nextLevel(ThreatLevel.aman, 65);
      expect(l, ThreatLevel.tinggi);
      l = nextLevel(l, 71); // sudah di atas 70 tapi belum 73
      expect(l, ThreatLevel.tinggi);
      l = nextLevel(l, 73);
      expect(l, ThreatLevel.waspada);
      l = nextLevel(l, 83); // belum 85
      expect(l, ThreatLevel.waspada);
      l = nextLevel(l, 85);
      expect(l, ThreatLevel.aman);
    });
  });

  group('simpan pilihan panel & kolom', () {
    test('tersimpan dan dipulihkan', () async {
      final prefs = await freshPrefs();
      final a = containerWith(prefs);
      a.read(panelsProvider.notifier)
        ..setWilayah(false)
        ..setColumn('log', false);
      a.dispose();

      final b = containerWith(prefs);
      final p = b.read(panelsProvider);
      expect(p.wilayah, isFalse);
      expect(p.grafik, isTrue);
      expect(p.columns['log'], isFalse);
      expect(p.columns['gauge'], isTrue);
      b.dispose();
    });

    test('data rusak jatuh ke default', () async {
      final prefs = await freshPrefs({PanelsNotifier.prefsKey: '{bukan json'});
      final c = containerWith(prefs);
      expect(c.read(panelsProvider).wilayah, isTrue);
      c.dispose();
    });

    test('kolom baru yang belum ada di data tersimpan dibuka', () async {
      final prefs = await freshPrefs({
        PanelsNotifier.prefsKey: jsonEncode({
          'wilayah': true,
          'grafik': false,
          'terminal': true,
          'columns': {'log': false}, // kolom lain belum tersimpan
        }),
      });
      final c = containerWith(prefs);
      final p = c.read(panelsProvider);
      expect(p.grafik, isFalse);
      expect(p.columns['log'], isFalse);
      expect(p.columns['sumber'], isTrue);
      expect(p.columns.keys, columnKeys.map((k) => k.$1));
      c.dispose();
    });

    test('tanpa prefs (test lain) tetap jalan', () {
      final c = ProviderContainer();
      c.read(panelsProvider.notifier).setTerminal(false);
      expect(c.read(panelsProvider).terminal, isFalse);
      c.dispose();
    });
  });

  group('filter rentang waktu', () {
    final bars = List<double>.generate(18, (i) => i.toDouble());

    test('24J menampilkan semua; rentang pendek hanya bagian terbaru', () {
      expect(sliceRange(bars, RangeFilter.h24), bars);
      final h12 = sliceRange(bars, RangeFilter.h12);
      expect(h12.length, 9);
      expect(h12.last, 17);
      final h6 = sliceRange(bars, RangeFilter.h6);
      expect(h6.length, 5); // ceil(18/4)
      expect(h6, [13, 14, 15, 16, 17]);
    });

    test('minimal 3 batang dan data pendek tidak diubah', () {
      expect(sliceRange([1.0, 2, 3, 4, 5, 6], RangeFilter.h6).length, 3);
      expect(sliceRange([1.0, 2, 3], RangeFilter.h6), [1.0, 2, 3]);
      expect(sliceRange(<double>[], RangeFilter.h6), isEmpty);
    });

    test('label sumbu', () {
      expect(axisLabels(RangeFilter.h24), ['-24j', '-18j', '-12j', '-6j', 'kini']);
      expect(axisLabels(RangeFilter.h12), ['-12j', '-9j', '-6j', '-3j', 'kini']);
      expect(axisLabels(RangeFilter.h6), ['-6j', '-4,5j', '-3j', '-1,5j', 'kini']);
    });

    test('pilihan rentang tersimpan', () async {
      final prefs = await freshPrefs();
      final a = containerWith(prefs);
      expect(a.read(rangeProvider), RangeFilter.h24);
      a.read(rangeProvider.notifier).set(RangeFilter.h6);
      a.dispose();
      final b = containerWith(prefs);
      expect(b.read(rangeProvider), RangeFilter.h6);
      b.dispose();
    });
  });

  group('riwayat terminal', () {
    test('menambah, mengabaikan kosong & pengulangan langsung', () async {
      final c = containerWith(await freshPrefs());
      final n = c.read(terminalHistoryProvider.notifier);
      n
        ..add('help')
        ..add('  ')
        ..add('status')
        ..add('status')
        ..add('  scan ');
      expect(c.read(terminalHistoryProvider), ['help', 'status', 'scan']);
      c.dispose();
    });

    test('dibatasi $kMaxHistory dan tersimpan', () async {
      final prefs = await freshPrefs();
      final a = containerWith(prefs);
      for (var i = 0; i < kMaxHistory + 10; i++) {
        a.read(terminalHistoryProvider.notifier).add('cmd $i');
      }
      final h = a.read(terminalHistoryProvider);
      expect(h.length, kMaxHistory);
      expect(h.first, 'cmd 10');
      expect(h.last, 'cmd ${kMaxHistory + 9}');
      a.dispose();

      final b = containerWith(prefs);
      expect(b.read(terminalHistoryProvider).length, kMaxHistory);
      b.read(terminalHistoryProvider.notifier).clear();
      expect(b.read(terminalHistoryProvider), isEmpty);
      b.dispose();
      final c = containerWith(prefs);
      expect(c.read(terminalHistoryProvider), isEmpty);
      c.dispose();
    });
  });

  group('tarik-untuk-segarkan', () {
    test('simulator: refresh memajukan data walau sedang dijeda', () async {
      final ds = SimulatedDataSource(random: Random(3));
      ds.setLive(false);
      final before = ds.current.stats.attacks;
      await ds.refresh();
      expect(ds.current.stats.attacks, greaterThan(before));
      expect(ds.current.live, isFalse); // status jeda tidak berubah
      ds.dispose();
    });
  });

  group('peringatan ancaman tinggi', () {
    late StateProvider<double> gauge;
    late FakeNotifier fake;
    late DateTime now;
    late bool foreground;

    ProviderContainer make({bool enabled = true, double start = 90}) {
      gauge = StateProvider<double>((_) => start);
      fake = FakeNotifier();
      now = DateTime(2026, 12, 20, 12);
      foreground = false;
      final c = ProviderContainer(overrides: [
        statsProvider.overrideWith((ref) => statsWith(ref.watch(gauge))),
        alertNotifierProvider.overrideWithValue(fake),
        clockProvider.overrideWithValue(() => now),
        appForegroundProvider.overrideWithValue(() => foreground),
      ]);
      c.read(alertsEnabledProvider.notifier).set(enabled);
      c.listen(alertEventProvider, (_, __) {}); // menjaga provider tetap hidup
      return c;
    }

    test('memicu sekali saat status BERUBAH menjadi tinggi', () async {
      final c = make();
      c.read(gauge.notifier).state = 60;
      await pump();
      expect(c.read(alertEventProvider)?.score, 60);
      expect(fake.shown, [60]);
      c.read(gauge.notifier).state = 55; // masih tinggi: tidak memicu lagi
      await pump();
      expect(fake.shown, [60]);
      c.dispose();
    });

    test('tidak memicu bila aplikasi dibuka dengan status sudah tinggi', () async {
      final c = make(start: 50);
      await pump();
      expect(c.read(alertEventProvider), isNull);
      expect(fake.shown, isEmpty);
      c.dispose();
    });

    test('tidak memicu saat dimatikan pengguna', () async {
      final c = make(enabled: false);
      c.read(gauge.notifier).state = 60;
      await pump();
      expect(c.read(alertEventProvider), isNull);
      expect(fake.shown, isEmpty);
      c.dispose();
    });

    test('jeda antar peringatan (cooldown)', () async {
      final c = make();
      c.read(gauge.notifier).state = 60;
      await pump();
      c.read(gauge.notifier).state = 90; // pulih
      await pump();
      now = now.add(const Duration(seconds: 30));
      c.read(gauge.notifier).state = 60; // tinggi lagi < 2 menit
      await pump();
      expect(fake.shown.length, 1);

      c.read(gauge.notifier).state = 90;
      await pump();
      now = now.add(kAlertCooldown);
      c.read(gauge.notifier).state = 60;
      await pump();
      expect(fake.shown.length, 2);
      c.dispose();
    });

    test('di foreground hanya snackbar (event), tanpa notifikasi sistem', () async {
      final c = make();
      foreground = true;
      c.read(gauge.notifier).state = 60;
      await pump();
      expect(c.read(alertEventProvider), isNotNull);
      expect(fake.shown, isEmpty);
      c.dispose();
    });

    test('skor 0 (belum ada data) tidak memicu', () async {
      final c = make();
      c.read(gauge.notifier).state = 0;
      await pump();
      expect(c.read(alertEventProvider), isNull);
      c.dispose();
    });
  });
}
