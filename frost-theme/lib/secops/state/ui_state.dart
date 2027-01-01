import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prefs.dart';

const columnKeys = <(String, String)>[
  ('ancaman', 'Ancaman'),
  ('log', 'Log'),
  ('trafik', 'Trafik'),
  ('angka', 'Angka'),
  ('gauge', 'Gauge'),
  ('sumber', 'Sumber'),
];

/// Visibilitas panel & kolom.
class PanelsState {
  final bool wilayah, grafik, terminal;
  final Map<String, bool> columns;
  const PanelsState({
    this.wilayah = true,
    this.grafik = true,
    this.terminal = true,
    required this.columns,
  });

  factory PanelsState.defaults() =>
      PanelsState(columns: {for (final c in columnKeys) c.$1: true});

  Map<String, dynamic> toJson() =>
      {'wilayah': wilayah, 'grafik': grafik, 'terminal': terminal, 'columns': columns};

  /// Toleran: nilai rusak/hilang jatuh ke default, kolom baru (yang belum ada
  /// di data tersimpan) dibuka.
  factory PanelsState.fromJson(Object? raw) {
    if (raw is! Map) return PanelsState.defaults();
    bool b(Object? v) => v is bool ? v : true;
    final cols = raw['columns'];
    return PanelsState(
      wilayah: b(raw['wilayah']),
      grafik: b(raw['grafik']),
      terminal: b(raw['terminal']),
      columns: {for (final c in columnKeys) c.$1: cols is Map ? b(cols[c.$1]) : true},
    );
  }

  PanelsState copyWith({bool? wilayah, bool? grafik, bool? terminal, Map<String, bool>? columns}) =>
      PanelsState(
        wilayah: wilayah ?? this.wilayah,
        grafik: grafik ?? this.grafik,
        terminal: terminal ?? this.terminal,
        columns: columns ?? this.columns,
      );
}

class PanelsNotifier extends Notifier<PanelsState> {
  static const prefsKey = 'ui.panels.v1';

  @override
  PanelsState build() {
    final raw = ref.read(sharedPrefsProvider)?.getString(prefsKey);
    if (raw != null) {
      try {
        return PanelsState.fromJson(jsonDecode(raw));
      } catch (_) {/* data rusak: pakai default */}
    }
    return PanelsState.defaults();
  }

  void _set(PanelsState s) {
    state = s;
    ref.read(sharedPrefsProvider)?.setString(prefsKey, jsonEncode(s.toJson()));
  }

  void setWilayah(bool v) => _set(state.copyWith(wilayah: v));
  void setGrafik(bool v) => _set(state.copyWith(grafik: v));
  void setTerminal(bool v) => _set(state.copyWith(terminal: v));
  void setColumn(String key, bool v) =>
      _set(state.copyWith(columns: {...state.columns, key: v}));
}

final panelsProvider = NotifierProvider<PanelsNotifier, PanelsState>(PanelsNotifier.new);

/// Zoom/reset tampilan peta; `viewSeq` naik tiap permintaan zoom/reset.
class MapView {
  final double zoom;
  final int viewSeq;
  final bool reset;
  const MapView({this.zoom = 1, this.viewSeq = 0, this.reset = false});
}

class MapViewNotifier extends Notifier<MapView> {
  @override
  MapView build() => const MapView();

  void zoomBy(double d) {
    final z = (((state.zoom + d) * 10).round() / 10).clamp(0.6, 3.0).toDouble();
    state = MapView(zoom: z, viewSeq: state.viewSeq + 1, reset: false);
  }

  void resetView() => state = MapView(zoom: 1, viewSeq: state.viewSeq + 1, reset: true);
}

final mapViewProvider = NotifierProvider<MapViewNotifier, MapView>(MapViewNotifier.new);

// ───────────────────────── rentang waktu ─────────────────────────

/// Rentang waktu grafik batang. Data batang mewakili 24 jam terakhir; rentang
/// yang lebih pendek hanya menampilkan bagian paling baru.
enum RangeFilter {
  h6(6, '6J'),
  h12(12, '12J'),
  h24(24, '24J');

  final int hours;
  final String label;
  const RangeFilter(this.hours, this.label);
}

/// Ambil bagian terbaru dari [values] sesuai [r] (minimal 3 batang).
List<T> sliceRange<T>(List<T> values, RangeFilter r) {
  if (r == RangeFilter.h24 || values.length <= 3) return values;
  final n = (values.length * r.hours / 24).ceil().clamp(3, values.length).toInt();
  return values.sublist(values.length - n);
}

/// Lima label sumbu waktu relatif: -24j … kini.
List<String> axisLabels(RangeFilter r) {
  String f(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  return [
    for (var i = 0; i < 4; i++) '-${f(r.hours * (4 - i) / 4)}j',
    'kini',
  ];
}

class RangeNotifier extends Notifier<RangeFilter> {
  static const prefsKey = 'ui.range.v1';

  @override
  RangeFilter build() {
    final name = ref.read(sharedPrefsProvider)?.getString(prefsKey);
    return RangeFilter.values.firstWhere((r) => r.name == name, orElse: () => RangeFilter.h24);
  }

  void set(RangeFilter r) {
    state = r;
    ref.read(sharedPrefsProvider)?.setString(prefsKey, r.name);
  }
}

final rangeProvider = NotifierProvider<RangeNotifier, RangeFilter>(RangeNotifier.new);

// ───────────────────────── riwayat terminal ─────────────────────────

const kMaxHistory = 50;

class TerminalHistoryNotifier extends Notifier<List<String>> {
  static const prefsKey = 'terminal.history.v1';

  @override
  List<String> build() =>
      ref.read(sharedPrefsProvider)?.getStringList(prefsKey) ?? const <String>[];

  /// Perintah terlama di indeks 0. Perintah kosong dan pengulangan langsung
  /// diabaikan; daftar dibatasi [kMaxHistory].
  void add(String cmd) {
    final c = cmd.trim();
    if (c.isEmpty || (state.isNotEmpty && state.last == c)) return;
    final next = [...state, c];
    _set(next.length > kMaxHistory ? next.sublist(next.length - kMaxHistory) : next);
  }

  void clear() => _set(const []);

  void _set(List<String> v) {
    state = v;
    ref.read(sharedPrefsProvider)?.setStringList(prefsKey, v);
  }
}

final terminalHistoryProvider =
    NotifierProvider<TerminalHistoryNotifier, List<String>>(TerminalHistoryNotifier.new);

// ───────────────────────── notifikasi ─────────────────────────

/// Peringatan "ancaman tinggi" aktif/tidak. Default mati: pengguna memilih
/// sendiri (dan memberi izin notifikasi sistem) lewat tombol lonceng.
class AlertsEnabledNotifier extends Notifier<bool> {
  static const prefsKey = 'alerts.enabled.v1';

  @override
  bool build() => ref.read(sharedPrefsProvider)?.getBool(prefsKey) ?? false;

  void set(bool v) {
    state = v;
    ref.read(sharedPrefsProvider)?.setBool(prefsKey, v);
  }
}

final alertsEnabledProvider =
    NotifierProvider<AlertsEnabledNotifier, bool>(AlertsEnabledNotifier.new);

// ───────────────────────── alur S-Terminal ─────────────────────────

/// Layar aktif di tab S-Terminal. Default: SEC-OPS (peta + konsol); perintah
/// `shell` di konsol membuka shell Linux, tombol "◂ SEC-OPS" kembali.
enum SHubView { secops, linux }

class HubViewNotifier extends Notifier<SHubView> {
  @override
  SHubView build() => SHubView.secops;

  void set(SHubView v) => state = v;
}

final hubViewProvider = NotifierProvider<HubViewNotifier, SHubView>(HubViewNotifier.new);

