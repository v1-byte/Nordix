// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';


import '../core/palette.dart';
import '../core/responsive.dart';
import '../data/models.dart';
import '../state/auto_ping.dart';
import '../state/my_location.dart';
import '../state/providers.dart';
import '../state/rekam.dart';
import '../state/signal.dart';
import '../state/ui_state.dart';
import 'map_fx.dart';
import 'sat_globe.dart';
import 'threat_globe.dart';

class Region {
  final String label, city;
  final double lat, lng;
  const Region(this.label, this.city, this.lat, this.lng);
}

const regions = <Region>[
  Region('Indonesia', 'Jakarta', -6.17147, 106.82649),
  Region('Singapura', 'Singapura', 1.29087, 103.85238),
  Region('Eropa', 'Berlin', 52.51604, 13.37691),
  Region('Amerika Serikat', 'New York', 40.71453, -74.00712),
  Region('Australia', 'Sydney', -33.87073, 151.20788),
];

/// Getter karena warnanya mengikuti tema aktif.
List<(String, Color)> get _legend => [
  ('10–49', P.tone(const Color(0xFF4A2E08))),
  ('50–69', P.tone(const Color(0xFF8A5200))),
  ('70–81', P.tone(const Color(0xFFC46A00))),
  ('82–89', P.tone(const Color(0xFFFF9500))),
  ('90+', P.tone(const Color(0xFFFFC266))),
  ('Tidak ada data', P.tone(const Color(0xFF33475C))),
];


Color intensityColor(double v) {
  if (v >= 90) return P.tone(const Color(0xFFFFC266));
  if (v >= 82) return P.tone(const Color(0xFFFF9500));
  if (v >= 70) return P.tone(const Color(0xFFC46A00));
  if (v >= 50) return P.tone(const Color(0xFF8A5200));
  return P.tone(const Color(0xFF4A2E08));
}

const _nameMap = {
  'Indonesia': 'Indonesia',
  'Singapura': 'Singapura',
  'Amerika Serikat': 'USA',
  'Australia': 'Australia',
};

/// Intensitas wilayah (Eropa = rata-rata, karena tidak ada di data sumber).
/// 0 bila negaranya tidak ada di data: server hanya mengirim 5 teratas.
double intensityOf(List<NamedVal> countries, Region r) {
  final key = _nameMap[r.label];
  if (key != null) {
    for (final c in countries) {
      if (c.name == key) return c.val;
    }
    return 0;
  }
  if (countries.isEmpty) return 0;
  return countries.map((c) => c.val).reduce((a, b) => a + b) /
      countries.length;
}


/// Kota pemantau tambahan; `ri` = indeks wilayah induk di [regions].
class Hub {
  final String name;
  final int ri;
  final double lat, lng, offset; // offset terhadap intensitas wilayah induk
  const Hub(this.name, this.ri, this.lat, this.lng, this.offset);
}

const hubs = <Hub>[
  // Indonesia (0)
  Hub('Surabaya', 0, -7.2575, 112.7521, -6),
  Hub('Medan', 0, 3.5952, 98.6722, -12),
  Hub('Makassar', 0, -5.1477, 119.4327, -16),
  Hub('Balikpapan', 0, -1.2379, 116.8529, -20),
  // Asia lain (induk Singapura, 1)
  Hub('Bangkok', 1, 13.7563, 100.5018, -8),
  Hub('Hong Kong', 1, 22.3193, 114.1694, -3),
  Hub('Tokyo', 1, 35.6762, 139.6503, -5),
  Hub('Seoul', 1, 37.5665, 126.9780, -9),
  Hub('Mumbai', 1, 19.0760, 72.8777, 0),
  Hub('Dubai', 1, 25.2048, 55.2708, -11),
  // Eropa (2)
  Hub('London', 2, 51.5074, -0.1278, 3),
  Hub('Paris', 2, 48.8566, 2.3522, -4),
  Hub('Frankfurt', 2, 50.1109, 8.6821, 2),
  Hub('Moskow', 2, 55.7558, 37.6173, -7),
  Hub('Istanbul', 2, 41.0082, 28.9784, -14),
  // Amerika Serikat (3)
  Hub('Los Angeles', 3, 34.0522, -118.2437, -2),
  Hub('Chicago', 3, 41.8781, -87.6298, -6),
  Hub('Dallas', 3, 32.7767, -96.7970, -10),
  Hub('Miami', 3, 25.7617, -80.1918, -13),
  // Australia (4)
  Hub('Melbourne', 4, -37.8136, 144.9631, -5),
  Hub('Perth', 4, -31.9505, 115.8605, -12),
  Hub('Brisbane', 4, -27.4698, 153.0251, -15),
  Hub('Auckland', 4, -36.8509, 174.7645, -21),
];

double hubIntensity(List<NamedVal> countries, Hub h) =>
    (intensityOf(countries, regions[h.ri]) + h.offset).clamp(10.0, 99.0).toDouble();


const _isoSim = {
  'USA': 'USA',
  'IDN': 'Indonesia',
  'SGP': 'Singapura',
  'IND': 'India',
  'AUS': 'Australia',
};

/// Negara lain -> (indeks wilayah induk, selisih intensitas).
const _isoRegion = <String, (int, double)>{
  'CHN': (1, -6), 'JPN': (1, -5), 'KOR': (1, -9), 'THA': (1, -8), 'MYS': (1, -4),
  'VNM': (1, -12), 'PHL': (1, -10), 'MMR': (1, -20), 'ARE': (1, -11), 'SAU': (1, -15),
  'GBR': (2, 3), 'FRA': (2, -4), 'DEU': (2, 0), 'ITA': (2, -6), 'ESP': (2, -9),
  'NLD': (2, -3), 'POL': (2, -12), 'RUS': (2, -8), 'TUR': (2, -14), 'UKR': (2, -18),
  'CAN': (3, -10), 'MEX': (3, -18), 'BRA': (3, -24),
  'NZL': (4, -14), 'PNG': (0, -25),
};

double? countryValue(List<NamedVal> countries, String iso) {
  final n = _isoSim[iso];
  if (n != null) {
    for (final c in countries) {
      if (c.name == n) return c.val;
    }
    return null;
  }
  final m = _isoRegion[iso];
  if (m == null) return null;
  final base = intensityOf(countries, regions[m.$1]);
  if (base == 0) return null;
  return (base + m.$2).clamp(10.0, 99.0).toDouble();
}


/// Peta wilayah serangan: peta gelap + 5 pin bernomor, overlay angka, legenda, dan daftar wilayah.
///
/// Tidak menerima data lewat konstruktor: tiap bagian membaca provider sendiri
/// sehingga hanya bagian yang datanya berubah yang dibangun ulang.
class RegionMapBlock extends ConsumerStatefulWidget {
  const RegionMapBlock({super.key});

  @override
  ConsumerState<RegionMapBlock> createState() => _RegionMapBlockState();
}

class _RegionMapBlockState extends ConsumerState<RegionMapBlock> {
  bool _dragOn = false;
  bool _labels = false;
  // Peta bersih: tanpa tulisan di atas peta (nama wilayah/kota/benua, angka, legenda, banner).
  // Atribusi sumber peta tetap lewat tombol ⓘ. Tombol "Tampilkan tulisan" membukanya lagi.
  bool _showText = false;
  int? _selected;
  // Globe satelit bila WebView tersedia; globe gambar lama jadi cadangan.
  bool _sat = WebViewPlatform.instance != null;

  void _satFailed() {
    setState(() => _sat = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('Peta satelit gagal dimuat. Menampilkan globe offline.')));
  }

  void _select(int i) => setState(() => _selected = i);

  void _fitWorld() => setState(() => _selected = null);

  Future<void> _openDirections(Region r) async {
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${r.lat},${r.lng}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(builder: (context, cons) {
    final w = cons.maxWidth.isFinite ? cons.maxWidth : MediaQuery.sizeOf(context).width;
    final big = (w * .054).clamp(18.4, 27.2).toDouble();
    final huge = (w * .064).clamp(21.6, 32.0).toDouble();
    final mapH = mapHeightFor(w, screenH);

    return Column(children: [
      Container(
        color: P.mapBg,
        height: mapH,
        // Overlay di atas peta berposisi tetap: skala teks sistem dibatasi 1,25x
        // agar tidak saling menimpa. Daftar wilayah di bawah memakai skala penuh.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.25,
          child: Stack(children: [
          RepaintBoundary(
              child: Semantics(
            label:
                'Peta dunia wilayah serangan: Indonesia, Singapura, Eropa, Amerika Serikat, dan Australia',
            child: Consumer(builder: (context, ref, _) {
              final countries = ref.watch(countriesProvider);
              final view = ref.watch(mapViewProvider);
              final ping = ref.watch(autoPingProvider);
              if (_sat) {
                return SatGlobe(
                  pins: [for (final r in regions) (r.lat, r.lng)],
                  me: ref.watch(myLocationProvider),
                  sinyal: ref.watch(sinyalProvider),
                  jejak: ref.watch(rekamProvider),
                  selected: _selected,
                  zoom: view.zoom,
                  viewSeq: view.viewSeq,
                  drag: _dragOn,
                  waves: !_labels,
                  flows: ref.watch(snapshotProvider.select((s) => s.flows)),
                  onSelect: _select,
                  onFail: _satFailed,
                  pingSeq: ping.sent,
                  pingOk: ping.ms != null,
                );
              }
              return ThreatGlobe(
                pins: [for (final r in regions) (r.lat, r.lng)],
                me: ref.watch(myLocationProvider),
                selected: _selected,
                zoom: view.zoom,
                viewSeq: view.viewSeq,
                drag: _dragOn,
                waves: !_labels,
                valueOf: (iso) => countryValue(countries, iso),
                colorOf: intensityColor,
                onSelect: _select,
                flows: ref.watch(snapshotProvider.select((s) => s.flows)),
              );
            }),
          )),
          // grid, vignet, bingkai sudut & garis pindai
          if (!_sat) const Positioned.fill(child: RepaintBoundary(child: HudOverlay())),
          // status auto ping; ketuk untuk berhenti
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(
              child: Consumer(builder: (context, ref, _) {
                final p = ref.watch(autoPingProvider);
                if (!p.on) return const SizedBox.shrink();
                return GestureDetector(
                  onTap: ref.read(autoPingProvider.notifier).stop,
                  child: _Glass(
                    bg: P.tone(const Color(0xD902060B)),
                    border: p.sent > 0 && p.ms == null ? P.orange : P.green,
                    child: Text('${p.label}  ✕', style: tx(8.5, color: Colors.white)),
                  ),
                );
              }),
            ),
          ),
          // info atribusi
          Positioned(
            right: 6,
            bottom: _sat ? 30 : 6,
            child: Semantics(
              button: true,
              label: 'Info sumber peta',
              child: GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => AlertDialog(
                    backgroundColor: P.panel,
                    content: Text(_sat
                        ? 'Citra dan label: Esri, Maxar, dan kontributor\nLampu malam: NASA GIBS. Relief: Terrain Tiles.\nTitik serangan hanya dari server; lokasinya perkiraan GeoIP.'
                        : 'Batas negara: Natural Earth\nTitik serangan hanya dari server; lokasinya perkiraan GeoIP.',
                        style: tx(11)),
                  ),
                ),
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          color: P.tone(const Color(0xB3000000)), shape: BoxShape.circle),
                      child: Icon(Icons.info, size: 20, color: P.tone(const Color(0xFFE0E6EC))),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // kiri atas: angka utama
          if (_showText) Positioned(left: 8, top: 8, child: _StatsOverlay(big: big)),
          // kanan atas: legenda intensitas
          if (_showText)
          Positioned(
            right: 8,
            top: 8,
            child: IgnorePointer(
              child: _Glass(
                bg: P.tone(const Color(0xA802060B)),
                border: P.tone(const Color(0x386FA8C9)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('INTENSITAS',
                      style: tx(7.5, color: Colors.white, w: FontWeight.w800, ls: 1.3)),
                  const SizedBox(height: 4),
                  for (final (range, color) in _legend)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: P.tone(const Color(0x38FFFFFF)))),
                        ),
                        const SizedBox(width: 6),
                        Text(range, style: tx(8, color: P.ink)),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
          // tombol kontrol peta
          Positioned(
            left: 8,
            top: 158,
            child: Column(children: [
              _MapBtn(
                icon: _dragOn ? Icons.pan_tool : Icons.pan_tool_outlined,
                active: _dragOn,
                label: _dragOn ? 'Geser peta aktif' : 'Aktifkan geser peta',
                onTap: () => setState(() => _dragOn = !_dragOn),
              ),
              const SizedBox(height: 2),
              _MapBtn(icon: Icons.fit_screen, label: 'Tampilkan seluruh dunia', onTap: _fitWorld),
              const SizedBox(height: 2),
              _MapBtn(
                icon: _showText ? Icons.text_fields : Icons.font_download_off_outlined,
                active: _showText,
                label: _showText ? 'Sembunyikan tulisan di peta' : 'Tampilkan tulisan di peta',
                onTap: () => setState(() => _showText = !_showText),
              ),
              const SizedBox(height: 2),
              _MapBtn(
                icon: Icons.waves,
                active: !_labels,
                label: _labels ? 'Ganti ke mode gelombang' : 'Ganti ke mode arus',
                onTap: () => setState(() => _labels = !_labels),
              ),
            ]),
          ),
          if (_dragOn && _showText)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: P.tone(const Color(0xB302060B)),
                      border: Border.all(color: P.orange.withOpacity(.6)),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text('GESER AKTIF',
                        style: tx(7.5, color: P.orange, w: FontWeight.w800, ls: 1)),
                  ),
                ),
              ),
            ),
          // penanda rekaman berjalan
          Positioned(
            top: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Consumer(builder: (context, ref, _) {
                final r = ref.watch(rekamProvider);
                if (!r.aktif) return const SizedBox.shrink();
                return GestureDetector(
                  onTap: ref.read(rekamProvider.notifier).berhenti,
                  child: _Glass(
                    bg: P.tone(const Color(0xD902060B)),
                    border: P.orange,
                    child: Text(
                        '● REKAM ${r.titik.length} titik${r.titik.isEmpty ? '' : '  ${r.titik.last.dbm} dBm'}  ✕',
                        style: tx(8.5, color: Colors.white)),
                  ),
                );
              }),
            ),
          ),
          // detail hasil perintah "sinyal"
          const Positioned(left: 56, right: 8, bottom: 34, child: _KartuSinyal()),
          // kartu detail wilayah terpilih
          if (_selected != null)
            Positioned(
              right: 8,
              bottom: 54,
              child: _DetailCard(
                i: _selected!,
                r: regions[_selected!],
                onClose: () => setState(() => _selected = null),
                onDirections: () => _openDirections(regions[_selected!]),
              ),
            ),
          // kiri bawah: total serangan
          if (_showText) Positioned(left: 8, bottom: 8, child: _TotalOverlay(huge: huge)),
        ])),
      ),
      // atribusi peta: wajib terlihat (syarat penyedia tile); di luar kanvas peta
      // supaya tidak terpotong dan ikut skala teks sistem
      if (_showText)
        Container(
          width: double.infinity,
          color: P.mapBg,
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
          child: Text('Batas negara: Natural Earth. Animasi ilustrasi.',
              style: tx(8, color: P.ink, h: 1.3)),
        ),
      // daftar wilayah
      Container(
        color: P.mapBg,
        child: LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 640 ? 5 : 2;
          const pad = 6.0, gap = 4.0;
          final itemW = (c.maxWidth - pad * 2 - gap * (cols - 1)) / cols - .01;
          return Padding(
            padding: const EdgeInsets.all(pad),
            child: Wrap(spacing: gap, runSpacing: 0, children: [
              for (var i = 0; i < regions.length; i++)
                SizedBox(
                  width: itemW,
                  child: _RegionRow(
                    i: i,
                    r: regions[i],
                    selected: _selected == i,
                    onTap: () => _select(i),
                    onDirections: () => _openDirections(regions[i]),
                  ),
                ),
            ]),
          );
        }),
      ),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: P.mapBg,
          border: Border(top: BorderSide(color: P.line18)),
        ),
        child: Text.rich(TextSpan(style: tx(9, color: P.ink), children: [
          TextSpan(text: 'Intensitas tertinggi: ', style: tx(9, color: P.dim)),
          for (final (code, pct) in const [
            ('USA', '95%'),
            ('IDN', '92%'),
            ('SGP', '90%'),
            ('IND', '88%')
          ]) ...[
            TextSpan(text: code, style: tx(9, color: Colors.white, w: FontWeight.w700)),
            const TextSpan(text: ' '),
            TextSpan(text: '$pct  ', style: tx(9, color: P.orange)),
          ],
        ])),
      ),
    ]);
    });
  }
}

class _KartuSinyal extends ConsumerWidget {
  const _KartuSinyal();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sinyalProvider);
    final saya = s?.saya;
    if (s == null || saya == null) return const SizedBox.shrink();
    final m = s.menara;
    String koord(Titik t) => '${t.lat.toStringAsFixed(6)}, ${t.lon.toStringAsFixed(6)}';
    return Align(
      alignment: Alignment.bottomLeft,
      child: GestureDetector(
        onTap: ref.read(sinyalProvider.notifier).hapus,
        child: _Glass(
          bg: P.tone(const Color(0xD902060B)),
          border: P.green,
          child: Text(
              [
                '${s.label}${s.dbm == null ? '' : '  ${s.dbm} dBm'}  ✕',
                'SAYA   ${koord(saya)}',
                'ALT ${s.altitude?.toStringAsFixed(1) ?? '?'} m   ±${s.akurasi?.round() ?? '?'} m',
                if (m != null) 'MENARA ${koord(m.titik)}',
                if (m != null)
                  '${(jarakMeter(saya, m.titik) / 1000).toStringAsFixed(2)} km  ${arahDerajat(saya, m.titik).round()}° ${mataAngin(arahDerajat(saya, m.titik))}',
                if (s.arah != null) 'SINYAL TERKUAT ${s.arah!.round()}° ${mataAngin(s.arah!)}',
              ].join('\n'),
              style: tx(8.5, color: Colors.white, h: 1.4)),
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  final Color bg, border;
  final Widget child;
  const _Glass({required this.bg, required this.border, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(4),
        ),
        child: child,
      );
}

class _Big extends StatelessWidget {
  final String label, value;
  final Color color;
  final double size;
  const _Big(this.label, this.value, this.color, this.size);
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: tx(7.5, color: P.ink, w: FontWeight.w700, ls: 1.2, h: 1.1)),
        Text(value,
            style: cond(size, color: color, h: 1.02, shadows: [
              Shadow(color: color.withOpacity(.53), blurRadius: 14),
              Shadow(color: P.tone(const Color(0xE6000000)), blurRadius: 3, offset: Offset(0, 1)),
            ])),
      ]);
}

class _RegionRow extends ConsumerWidget {
  final int i;
  final Region r;
  final bool selected;
  final VoidCallback onTap, onDirections;
  const _RegionRow(
      {required this.i,
      required this.r,
      required this.selected,
      required this.onTap,
      required this.onDirections});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final intensity = ref.watch(countriesProvider.select((c) => intensityOf(c, r)));
    return _row(intensity);
  }

  Widget _row(double intensity) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? P.orange.withOpacity(.14) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              padding: const EdgeInsets.all(3),
              margin: const EdgeInsets.only(top: 1),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: P.orange,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: P.orange.withOpacity(.55), blurRadius: 8)],
              ),
              child: FittedBox(
                child: Text('${i + 1}',
                    style: tx(10, color: P.tone(const Color(0xFF2A1500)), w: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(r.label.toUpperCase(),
                        style: cond(13, w: FontWeight.w600, ls: 1, h: 1.1)),
                  ),
                  Text('${intensity.round()}%',
                      style: tx(9, color: intensityColor(intensity), w: FontWeight.w800)),
                ]),
                const SizedBox(height: 2),
                Text(
                    '${r.city != r.label ? '${r.city} • ' : ''}Lokasi perkiraan (tingkat kota)',
                    style: tx(8, color: P.dim, h: 1.3)),
                const SizedBox(height: 2),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDirections,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('PETUNJUK ARAH ↗',
                        style: tx(8, color: P.orange, w: FontWeight.w700, ls: 0.4)),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
}


class _MapBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _MapBtn(
      {required this.icon, required this.label, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: active ? true : null,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // area sentuh 44x44, kotak visual 34x34
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: active ? P.orange : P.tone(const Color(0xB302060B)),
                  border: Border.all(color: active ? P.tone(const Color(0xE6FFCD8C)) : P.line30),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Icon(icon,
                    size: 18, color: active ? P.tone(const Color(0xFF2A1500)) : P.ink),
              ),
            ),
          ),
        ),
      );
}

class _DetailCard extends ConsumerWidget {
  final int i;
  final Region r;
  final VoidCallback onClose, onDirections;
  const _DetailCard(
      {required this.i,
      required this.r,
      required this.onClose,
      required this.onDirections});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countries = ref.watch(countriesProvider);
    final threats = ref.watch(threatsProvider);
    final perMin = ref.watch(statsProvider.select((s) => s.perMin));
    final v = intensityOf(countries, r);
    final total = regions.fold<double>(0, (a, x) => a + intensityOf(countries, x));
    final share = total == 0 ? 0.0 : perMin * v / total;
    final col = intensityColor(v);
    final cityHubs = hubs.where((h) => h.ri == i).toList();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 232),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: P.tone(const Color(0xEB02060B)),
          border: Border.all(color: P.orange.withOpacity(.55)),
          borderRadius: BorderRadius.circular(6),
          boxShadow: [BoxShadow(color: P.tone(const Color(0x99000000)), blurRadius: 14)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(
              width: 24,
              height: 24,
              padding: const EdgeInsets.all(3),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: P.orange, shape: BoxShape.circle),
              child: FittedBox(
                child: Text('${i + 1}',
                    style: tx(9, color: P.tone(const Color(0xFF2A1500)), w: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(r.label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cond(13, w: FontWeight.w600, ls: 1)),
            ),
            Semantics(
              button: true,
              label: 'Tutup detail wilayah',
              excludeSemantics: true,
              onTap: onClose,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.close, size: 18, color: P.dim),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Text('INTENSITAS', style: tx(7.5, color: P.dim, w: FontWeight.w700, ls: 1)),
            const Spacer(),
            Text('${v.round()}%', style: tx(10, color: col, w: FontWeight.w800)),
          ]),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (v / 100).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: P.tone(const Color(0x335A8CB9)),
              valueColor: AlwaysStoppedAnimation(col),
            ),
          ),
          const SizedBox(height: 6),
          Text('≈ ${fmt(share)} serangan/mnt', style: tx(9, color: P.ink)),
          Text('Target: Jakarta', style: tx(8, color: P.dim)),
          const SizedBox(height: 6),
          Text('JENIS DOMINAN',
              style: tx(7.5, color: P.dim, w: FontWeight.w700, ls: 1)),
          Text('${threats[i % threats.length].name} • ${threats[i % threats.length].val.round()}%',
              style: tx(9, color: P.ink, w: FontWeight.w700)),
          if (cityHubs.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('KOTA TERPANTAU (${cityHubs.length + 1})',
                style: tx(7.5, color: P.dim, w: FontWeight.w700, ls: 1)),
            const SizedBox(height: 2),
            Text.rich(TextSpan(children: [
              TextSpan(text: r.city, style: tx(8.5, color: Colors.white, w: FontWeight.w700)),
              for (final h in cityHubs) ...[
                TextSpan(text: ' • ', style: tx(8.5, color: P.mute)),
                TextSpan(text: h.name, style: tx(8.5, color: intensityColor(hubIntensity(countries, h)))),
              ],
            ]), style: tx(8.5, h: 1.35)),
          ],
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDirections,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('PETUNJUK ARAH ↗',
                  style: tx(8, color: P.orange, w: FontWeight.w700, ls: 0.4)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _StatsOverlay extends ConsumerWidget {
  final double big;
  const _StatsOverlay({required this.big});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(statsProvider);
    return IgnorePointer(
      child: _Glass(
        bg: P.tone(const Color(0x8C02060B)),
        border: P.tone(const Color(0x296FA8C9)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Big('SERANGAN/MNT', fmt(st.perMin), P.orange, big),
          const SizedBox(height: 6),
          _Big('DIBLOKIR', fmt(st.blocked), P.green, big),
          const SizedBox(height: 6),
          _Big('IP AKTIF', fmt(st.activeIps), P.cyan, big),
          const SizedBox(height: 6),
          _Big('AKURASI', '${dec(st.accuracy)}%', Colors.white, big),
        ]),
      ),
    );
  }
}

/// Kiri bawah peta: total serangan hari ini.
class _TotalOverlay extends ConsumerWidget {
  final double huge;
  const _TotalOverlay({required this.huge});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(statsProvider);
    return IgnorePointer(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 168),
        child: _Glass(
          bg: P.tone(const Color(0x9402060B)),
          border: P.tone(const Color(0x2E6FA8C9)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fmt(st.attacks),
                style: cond(huge, color: P.orange, h: 1, shadows: [
                  Shadow(color: P.orange.withOpacity(.65), blurRadius: 16)
                ])),
            const SizedBox(height: 4),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: 'SERANGAN HARI INI ',
                  style: tx(7.5, color: P.ink, w: FontWeight.w700, ls: 1)),
              TextSpan(
                  text: '+${fmt(st.perMin)}/MNT',
                  style: tx(7.5, color: P.cyan, w: FontWeight.w700, ls: 1)),
            ])),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: P.tone(const Color(0x99140A00)),
                border: Border.all(color: P.tone(const Color(0x8CFF9500))),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.warning_amber_rounded, size: 10, color: P.orange),
                const SizedBox(width: 4),
                Text('ANCAMAN: SEDANG',
                    style: tx(8, color: P.orange, w: FontWeight.w800, ls: 0.4)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
