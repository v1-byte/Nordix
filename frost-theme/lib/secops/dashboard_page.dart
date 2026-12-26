// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../terminal/terminal_page.dart';
import 'core/palette.dart';
import 'core/responsive.dart';
import 'data/models.dart';
import 'state/alerts.dart';
import 'state/providers.dart';
import 'state/ui_state.dart';
import 'widgets/charts.dart';
import 'widgets/common.dart';
import 'widgets/region_map.dart';
import 'widgets/terminal.dart';

Map<LogLevel, Color> get _levelColor => {
  LogLevel.blokir: P.red,
  LogLevel.waspada: P.warn,
  LogLevel.aman: P.green,
  LogLevel.info: P.cyan,
};

/// Halaman hanya menyusun tata letak. Tiap bagian di bawah ini membaca provider
/// miliknya sendiri, jadi tick data tidak membangun ulang seluruh halaman.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // Sesi shell tidak putus saat tata letak berubah (mis. layar diputar).
  final _terminalKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cls = screenClassOf(w);
    final pad = cls == ScreenClass.compact ? 8.0 : 12.0;
    return _AlertHost(
      child: Scaffold(
      backgroundColor: P.bg,
      body: SafeArea(
        child: _Refreshable(
          child: SingleChildScrollView(
          // selalu bisa ditarik, walau isi lebih pendek dari layar
          physics: const AlwaysScrollableScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: cls == ScreenClass.expanded ? kMaxContentWidth : 900),
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 10, pad, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Header(width: w),
                  if (cls == ScreenClass.expanded)
                    // tablet / landscape: peta + grafik di kiri, data + terminal di kanan
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Expanded(
                        flex: 11,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _WilayahSection(),
                          _GrafikSection(),
                        ]),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 9,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const _ColumnChips(),
                          const _ColumnsGrid(),
                          _TerminalSection(key: _terminalKey),
                        ]),
                      ),
                    ])
                  else ...[
                    const _WilayahSection(),
                    const _ColumnChips(),
                    const _ColumnsGrid(),
                    const _GrafikSection(),
                    _TerminalSection(key: _terminalKey),
                  ],
                  const SizedBox(height: 8),
                  Text('AEGIS',
                      textAlign: TextAlign.center,
                      style: tx(9, color: P.faint, ls: 1)),
                ]),
              ),
            ),
          ),
        ),
        ),
      ),
    ));
  }
}

/// Tarik-untuk-segarkan: minta sumber data mengirim potret baru.
class _Refreshable extends ConsumerWidget {
  final Widget child;
  const _Refreshable({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
        color: P.orange,
        backgroundColor: P.panel2,
        onRefresh: () => ref.read(dataSourceProvider).refresh(),
        child: child,
      );
}

/// Menampilkan snackbar saat status berubah menjadi ANCAMAN TINGGI.
class _AlertHost extends ConsumerWidget {
  final Widget child;
  const _AlertHost({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AlertEvent?>(alertEventProvider, (_, e) {
      if (e == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          backgroundColor: P.panel2,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: P.red),
          ),
          content: Row(children: [
            Icon(Icons.warning_amber_rounded, color: P.red),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Ancaman tinggi — skor aman turun ke ${e.score.round()}/100',
                  style: tx(11, color: Colors.white, w: FontWeight.w700)),
            ),
          ]),
        ));
    });
    return child;
  }
}

// ───────────────────────── header ─────────────────────────

class _Header extends StatelessWidget {
  final double width;
  const _Header({required this.width});

  @override
  Widget build(BuildContext context) =>
      const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Penanda(),
        SizedBox(height: 4),
        _Aigis(),
        SizedBox(height: 4),
        // satu baris: toggle panel mengisi sisa lebar, lalu tombol alert + LIVE
        Row(children: [
          Expanded(child: _PanelToggles()),
          _HeaderActions(),
        ]),
      ]);
}

/// Pita merah putih.
class _Penanda extends StatelessWidget {
  const _Penanda();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ColoredBox(color: Color(0xFFCE1126), child: SizedBox(height: 2)),
        const ColoredBox(color: Colors.white, child: SizedBox(height: 2)),
      ]);
}

/// Lambang AEGIS beserta artinya. Gambar: assets/nordix/aigis.png.
class _Aigis extends StatelessWidget {
  const _Aigis();

  /// Meregangkan [child] sampai selebar kolom teks, tanpa sisa ruang di kanan.
  Widget _penuh(double height, Widget child) => SizedBox(
        width: double.infinity,
        height: height,
        child: FittedBox(fit: BoxFit.fill, child: child),
      );

  @override
  Widget build(BuildContext context) => Row(children: [
        Image.asset(
          'assets/nordix/aigis.png',
          width: 120,
          height: 112,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => Icon(Icons.shield, size: 56, color: P.orange),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              header: true,
              label: 'AEGIS',
              excludeSemantics: true,
              // jarak antar huruf lewat Row, supaya tepi kiri & kanan rata
              child: _penuh(
                48,
                Row(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
                  for (final huruf in 'AEGIS'.split('')) Text(huruf, style: cond(40, h: 1)),
                ]),
              ),
            ),
            const SizedBox(height: 2),
            _penuh(16, Text('Advanced Ethical Guard & Intelligence Security', style: tx(10, color: P.orange, h: 1.35))),
            const SizedBox(height: 2),
            _penuh(16, Text('Komando Pertahanan dan Intelijen Siber', style: tx(10, color: P.dim, h: 1.35))),
          ]),
        ),
      ]);
}

class _HeaderActions extends StatelessWidget {
  const _HeaderActions();
  @override
  Widget build(BuildContext context) => const Row(
        mainAxisSize: MainAxisSize.min,
        children: [_AlertButton(), SizedBox(width: 2), _LiveButton()],
      );
}

class _AlertButton extends ConsumerWidget {
  const _AlertButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(alertsEnabledProvider);
    return IconBtn(
        label: on
            ? 'Matikan notifikasi ancaman tinggi'
            : 'Aktifkan notifikasi ancaman tinggi',
        icon: on ? Icons.notifications_active : Icons.notifications_off_outlined,
        size: 14,
        onTap: () async {
          final n = ref.read(alertsEnabledProvider.notifier);
          if (on) {
            n.set(false);
            return;
          }
          n.set(true);
          final granted = await ref.read(alertNotifierProvider).requestPermission();
          if (!context.mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: P.panel2,
              content: Text(
                granted
                    ? 'Notifikasi ancaman tinggi aktif'
                    : 'Peringatan aktif di dalam aplikasi. Izin notifikasi sistem belum diberikan.',
                style: tx(11, color: Colors.white),
              ),
            ));
        },
    );
  }
}

class _LiveButton extends ConsumerWidget {
  const _LiveButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveProvider);
    return Semantics(
      button: true,
      toggled: live,
      label: live ? 'LIVE' : 'JEDA',
      excludeSemantics: true,
      onTap: () => ref.read(dataSourceProvider).setLive(!live),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ref.read(dataSourceProvider).setLive(!live),
        // area sentuh tetap 44 px
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: live
                    ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [P.tone(const Color(0xFFA8E6FB)), P.tone(const Color(0xFF5CC8F0)), P.cyan],
                  stops: [0, .55, 1])
                    : null,
                color: live ? null : P.panel2,
                border: Border.all(color: live ? P.tone(const Color(0xF2BEEEFF)) : P.line30),
                boxShadow: live ? [BoxShadow(color: P.cyan.withOpacity(.6), blurRadius: 16)] : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                  PingDot(color: live ? P.tone(const Color(0xFF03222F)) : P.dim, ping: live),
                  const SizedBox(width: 6),
                  Text(live ? 'LIVE' : 'JEDA',
                    style: tx(11,
                      color: live ? P.tone(const Color(0xFF03222F)) : P.dim,
                      w: FontWeight.w800,
                      ls: 1.6)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── chip & toggle ─────────────────────────

class _PanelToggles extends ConsumerWidget {
  const _PanelToggles();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(panelsProvider);
    final n = ref.read(panelsProvider.notifier);
    // flex mengikuti panjang label supaya ketiganya mengisi baris dengan rata
    return Row(spacing: 5, children: [
      Expanded(
        flex: 9,
        child: ToggleChip(fill: true, label: 'Wilayah', on: p.wilayah, onTap: () => n.setWilayah(!p.wilayah)),
      ),
      Expanded(
        flex: 8,
        child: ToggleChip(fill: true, label: 'Grafik', on: p.grafik, onTap: () => n.setGrafik(!p.grafik)),
      ),
      Expanded(
        flex: 11,
        child: ToggleChip(fill: true, label: 'AEGIS', on: p.terminal, onTap: () => n.setTerminal(!p.terminal)),
      ),
    ]);
  }
}

class _ColumnChips extends ConsumerWidget {
  const _ColumnChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cols = ref.watch(panelsProvider.select((p) => p.columns));
    final n = ref.read(panelsProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: 10, left: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(spacing: 4, children: [
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Text('KOLOM', style: tx(8.5, color: P.dim, w: FontWeight.w700, ls: 1.4)),
        ),
        for (final c in columnKeys)
          ToggleChip(
            big: false,
            label: c.$2,
            on: cols[c.$1]!,
            onTap: () => n.setColumn(c.$1, !cols[c.$1]!),
          ),
        ]),
      ),
    );
  }
}

Widget _panelHeader(IconData icon, Widget title, VoidCallback onClose, String closeLabel,
    {List<Widget> actions = const []}) {
  return Container(
    padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: P.line18))),
    child: Row(children: [
      Icon(icon, size: 17, color: P.cyan),
      const SizedBox(width: 8),
      Expanded(child: Semantics(header: true, child: title)),
      ...actions,
      IconBtn(label: closeLabel, icon: Icons.close, onTap: onClose),
    ]),
  );
}

// ───────────────────────── wilayah ─────────────────────────

class _WilayahSection extends ConsumerWidget {
  const _WilayahSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(panelsProvider.select((p) => p.wilayah));
    return Fold(open: open, child: const _WilayahPanel());
  }
}

class _WilayahPanel extends ConsumerWidget {
  const _WilayahPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.read(mapViewProvider.notifier);
    return PanelBox(
      borderColor: P.tone(const Color(0x80FF9500)),
      shadow: [
        BoxShadow(color: P.tone(const Color(0x24FF9500)), spreadRadius: 1),
        BoxShadow(color: P.tone(const Color(0x80000000)), blurRadius: 34, offset: Offset(0, 12)),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _panelHeader(
          Icons.public,
          Consumer(builder: (context, ref, _) {
            final zoom = ref.watch(mapViewProvider.select((m) => m.zoom));
            return Text.rich(TextSpan(children: [
              const TextSpan(text: 'v1.012.1 '),
              TextSpan(text: '${dec(zoom)}×', style: tx(9, color: P.dim, w: FontWeight.w400)),
            ]), style: cond(14, w: FontWeight.w600, ls: 1));
          }),
          () => ref.read(panelsProvider.notifier).setWilayah(false),
          'Tutup panel wilayah',
          actions: [
            IconBtn(label: 'Perkecil', icon: Icons.remove, onTap: () => map.zoomBy(-0.3)),
            IconBtn(label: 'Perbesar', icon: Icons.add, onTap: () => map.zoomBy(0.3)),
            IconBtn(label: 'Atur ulang tampilan', icon: Icons.refresh, size: 12, onTap: map.resetView),
          ],
        ),
        const RegionMapBlock(),
      ]),
    );
  }
}

// ───────────────────────── kolom data ─────────────────────────

class _ColumnsGrid extends ConsumerWidget {
  const _ColumnsGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cols = ref.watch(panelsProvider.select((p) => p.columns));
    final cards = <Widget>[
      if (cols['ancaman']!) const _ThreatCard(key: ValueKey('ancaman')),
      if (cols['log']!) const _LogCard(key: ValueKey('log')),
      if (cols['trafik']!) const _TrafficCard(key: ValueKey('trafik')),
      if (cols['angka']!) const _StatsCard(key: ValueKey('angka')),
      if (cols['gauge']!) const _GaugeCard(key: ValueKey('gauge')),
      if (cols['sumber']!) const _SourceCard(key: ValueKey('sumber')),
    ];

    Widget body;
    if (cards.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Text('Semua kolom ditutup.', style: tx(10, color: P.dim)),
      );
    } else {
      // Jumlah kolom mengikuti lebar yang tersedia DAN skala teks sistem:
      // ponsel potret 2 kolom, teks besar 1 kolom, tablet/landscape 3 kolom.
      body = LayoutBuilder(builder: (context, c) {
        final perRow = columnsFor(c.maxWidth, textScaleOf(context));
        final rows = <Widget>[];
        for (var i = 0; i < cards.length; i += perRow) {
          final chunk = cards.sublist(i, min(i + perRow, cards.length));
          rows.add(IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = 0; j < perRow; j++)
                Expanded(child: j < chunk.length ? chunk[j] : const SizedBox.shrink()),
            ]),
          ));
        }
        return Column(children: rows);
      });
    }
    return Semantics(label: 'Kolom data', child: PanelBox(child: body));
  }
}

VoidCallback _closeColumn(WidgetRef ref, String key) =>
    () => ref.read(panelsProvider.notifier).setColumn(key, false);

class _ThreatCard extends ConsumerWidget {
  const _ThreatCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threats = ref.watch(threatsProvider);
    return ColumnCard(
      title: 'ANCAMAN',
      icon: Icons.warning_amber_rounded,
      onClose: _closeColumn(ref, 'ancaman'),
      child: Column(children: [
        for (final t in threats) BarMeter(name: t.name, val: t.val, color: P.orange),
      ]),
    );
  }
}

class _LogCard extends ConsumerWidget {
  const _LogCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(logsProvider);
    return ColumnCard(
      title: 'LOG',
      icon: Icons.list_alt,
      onClose: _closeColumn(ref, 'log'),
      child: Column(children: [
        for (final l in logs.take(5))
          Padding(
            key: ValueKey(l.id),
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(top: 3, right: 6),
                decoration: BoxDecoration(
                  color: _levelColor[l.level],
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: _levelColor[l.level]!, blurRadius: 5)],
                ),
              ),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${l.time.substring(0, 5)} ', style: tx(8.5, color: P.mute)),
                  TextSpan(text: l.msg, style: tx(8.5, color: P.soft, h: 1.25)),
                ])),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _TrafficCard extends ConsumerWidget {
  const _TrafficCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final traffic = ref.watch(trafficProvider);
    final avg = traffic.isEmpty ? 0.0 : traffic.reduce((a, b) => a + b) / traffic.length / 9;
    return ColumnCard(
      title: 'TRAFIK',
      icon: Icons.show_chart,
      onClose: _closeColumn(ref, 'trafik'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BarsRow(values: traffic, height: 104, gap: 3, radius: 2, deco: trafficBar),
        const SizedBox(height: 8),
        Text.rich(TextSpan(children: [
          TextSpan(text: dec(avg), style: cond(19, color: P.cyan)),
          TextSpan(text: ' Gbps masuk', style: tx(9.5, color: P.dim)),
        ])),
      ]),
    );
  }
}

class _StatsCard extends ConsumerWidget {
  const _StatsCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(statsProvider);
    return ColumnCard(
      title: 'ANGKA',
      icon: Icons.tag,
      onClose: _closeColumn(ref, 'angka'),
      child: Column(children: [
        StatRow(label: 'Serangan/mnt', val: fmt(s.perMin), color: P.orange),
        StatRow(label: 'Diblokir', val: fmt(s.blocked), color: P.green),
        StatRow(label: 'IP aktif', val: fmt(s.activeIps), color: P.cyan),
        StatRow(label: 'Akurasi', val: '${dec(s.accuracy)}%', color: Colors.white),
        StatRow(label: 'Skor aman', val: '${s.gauge.round()}/100', color: P.cyan),
        StatRow(label: 'Node terpantau', val: fmt(s.nodeCount), color: P.orange),
      ]),
    );
  }
}

class _GaugeCard extends ConsumerWidget {
  const _GaugeCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gauge = ref.watch(statsProvider.select((s) => s.gauge));
    return ColumnCard(
      title: 'GAUGE',
      icon: Icons.speed,
      onClose: _closeColumn(ref, 'gauge'),
      child: GaugeWidget(val: gauge),
    );
  }
}

class _SourceCard extends ConsumerWidget {
  const _SourceCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sorted = [...ref.watch(countriesProvider)]..sort((a, b) => b.val.compareTo(a.val));
    return ColumnCard(
      title: 'SUMBER',
      icon: Icons.place_outlined,
      onClose: _closeColumn(ref, 'sumber'),
      child: Column(children: [
        for (var i = 0; i < sorted.length; i++)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 16,
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text('${i + 1}',
                    style: tx(9.5, color: i == 0 ? P.orange : P.dim, w: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: BarMeter(
                  name: sorted[i].name,
                  val: sorted[i].val,
                  color: i % 2 == 1 ? P.cyan : P.orange),
            ),
          ]),
      ]),
    );
  }
}

// ───────────────────────── grafik ─────────────────────────

class _GrafikSection extends ConsumerWidget {
  const _GrafikSection();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(panelsProvider.select((p) => p.grafik));
    return Fold(open: open, child: const _GrafikPanel());
  }
}

class _GrafikPanel extends ConsumerWidget {
  const _GrafikPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sepRight = BoxDecoration(border: Border(right: BorderSide(color: P.line18)));
    final sepBottom = BoxDecoration(border: Border(bottom: BorderSide(color: P.line18)));
    return PanelBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _panelHeader(
          Icons.bar_chart,
          Text('GRAFIK SERANGAN', style: cond(15, w: FontWeight.w600, ls: 2.1)),
          () => ref.read(panelsProvider.notifier).setGrafik(false),
          'Tutup panel grafik',
        ),
        const _RangeBar(),
        LayoutBuilder(builder: (context, c) {
          final stacked = c.maxWidth < 520 || textScaleOf(context) > 1.3;
          if (stacked) {
            return Column(children: [
              _DonutHalf(decoration: sepBottom),
              const _PieHalf(),
            ]);
          }
          return IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _DonutHalf(decoration: sepRight)),
              const Expanded(child: _PieHalf()),
            ]),
          );
        }),
      ]),
    );
  }
}

class _RangeBar extends ConsumerWidget {
  const _RangeBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sel = ref.watch(rangeProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Wrap(spacing: 4, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Text('RENTANG', style: tx(8.5, color: P.dim, w: FontWeight.w700, ls: 1.4)),
        ),
        for (final r in RangeFilter.values)
          ToggleChip(
            big: false,
            label: r.label,
            on: sel == r,
            onTap: () => ref.read(rangeProvider.notifier).set(r),
          ),
      ]),
    );
  }
}

/// Sumbu waktu relatif mengikuti rentang. Pada teks sangat besar hanya 3 label.
class _TimeAxis extends ConsumerWidget {
  const _TimeAxis();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = axisLabels(ref.watch(rangeProvider));
    final labels = textScaleOf(context) > 1.3 ? [all[0], all[2], all[4]] : all;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [for (final t in labels) Text(t, style: tx(8, color: P.mute))],
    );
  }
}

class _DonutHalf extends ConsumerWidget {
  final BoxDecoration decoration;
  const _DonutHalf({required this.decoration});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final donut = ref.watch(donutProvider);
    final range = ref.watch(rangeProvider);
    final bars = sliceRange(ref.watch(bigBarsProvider), range);
    return Container(
      decoration: decoration,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          DonutWidget(
              data: donut, size: 92, center: '${donut[0].round()}%', sub: 'PHISHING'),
          const SizedBox(width: 8),
          Expanded(
            child: Column(children: [
              LegendRow(color: P.orange, label: 'Phishing', val: donut[0]),
              LegendRow(color: P.cyan, label: 'DDoS', val: donut[1]),
              LegendRow(color: P.teal, label: 'Lainnya', val: donut[2]),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        BarsRow(values: bars, height: 112, gap: 3, radius: 3, clampMin: true, deco: bigBar),
        const SizedBox(height: 4),
        const _TimeAxis(),
      ]),
    );
  }
}

class _PieHalf extends ConsumerWidget {
  const _PieHalf();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pie = ref.watch(pieProvider);
    final range = ref.watch(rangeProvider);
    final bars = sliceRange(ref.watch(smallBarsProvider), range);
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PieWidget(data: pie, size: 92),
          const SizedBox(width: 8),
          Expanded(
            child: Column(children: [
              LegendRow(color: P.orange, label: 'Masuk', val: pie[0]),
              LegendRow(color: P.cyan, label: 'Keluar', val: pie[1]),
              LegendRow(color: P.steel, label: 'Internal', val: pie[2]),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        BarsRow(values: bars, height: 112, gap: 4, radius: 3, clampMin: true, deco: smallBar),
        const SizedBox(height: 4),
        const _TimeAxis(),
      ]),
    );
  }
}

// ───────────────────────── terminal ─────────────────────────

/// Semua terminal berjalan di panel ini: konsol AEGIS dan shell Linux.
class _TerminalSection extends ConsumerStatefulWidget {
  const _TerminalSection({super.key});

  @override
  ConsumerState<_TerminalSection> createState() => _TerminalSectionState();
}

class _TerminalSectionState extends ConsumerState<_TerminalSection> {
  bool _shellOpened = false;

  /// Buka panel dan gulir ke sana saat shell diminta.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(panelsProvider.notifier).setTerminal(true);
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 300));
      });

  @override
  Widget build(BuildContext context) {
    final linux = ref.watch(hubViewProvider) == SHubView.linux;
    final open = ref.watch(panelsProvider.select((p) => p.terminal));
    ref.listen(hubViewProvider, (_, v) {
      if (v == SHubView.linux) _reveal();
    });
    if (linux && !_shellOpened) {
      _shellOpened = true;
      _reveal();
    }
    final height = (MediaQuery.sizeOf(context).height * .5).clamp(360.0, 640.0);
    final command = context.findAncestorWidgetOfExactType<ShellCommand>()?.command;
    final hub = ref.read(hubViewProvider.notifier);
    return Fold(
      open: open,
      child: PanelBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _panelHeader(
            Icons.terminal,
            Text(linux ? 'AEGIS • LINUX' : 'AEGIS', style: cond(15, w: FontWeight.w600, ls: 2.1)),
            () => ref.read(panelsProvider.notifier).setTerminal(false),
            'Tutup terminal',
            actions: [
              IconBtn(
                label: linux ? 'Konsol AEGIS' : 'Shell Linux',
                icon: linux ? Icons.shield_outlined : Icons.code,
                onTap: () => hub.set(linux ? SHubView.secops : SHubView.linux),
              ),
            ],
          ),
          // Keduanya tetap hidup saat disembunyikan, jadi sesi tidak terputus.
          Offstage(
            offstage: linux,
            child: ExcludeFocus(excluding: linux, child: TickerMode(enabled: !linux, child: const SecOpsConsole())),
          ),
          if (_shellOpened)
            Offstage(
              offstage: !linux,
              child: ExcludeFocus(
                excluding: !linux,
                child: TickerMode(
                  enabled: linux,
                  child: SizedBox(height: height, child: TerminalPage(initialCommand: command)),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Perintah pintasan yang dijalankan sekali di shell Linux.
class ShellCommand extends InheritedWidget {
  const ShellCommand({super.key, required this.command, required super.child});
  final String? command;

  @override
  bool updateShouldNotify(ShellCommand old) => old.command != command;
}
