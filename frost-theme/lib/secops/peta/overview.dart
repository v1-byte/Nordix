import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import 'data.dart';
import 'peta_page.dart';
import 'satelit.dart';

const _w = 1600.0, _h = 900.0;
const _north = 84.0, _south = -60.0;

Offset _xy(double lat, double lon) =>
    Offset((lon + 180) / 360 * _w, (_north - lat) / (_north - _south) * _h);

/// Nama wilayah, kota acuan, selisih UTC cadangan (jam), posisi kartu.
const _regions = [
  ('NORTH AMERICA', 'New York', -5, Offset(220, 135)),
  ('SOUTH AMERICA', 'São Paulo', -3, Offset(55, 505)),
  ('EUROPE', 'London', 0, Offset(690, 120)),
  ('AFRICA', 'Lagos', 1, Offset(755, 480)),
  ('MIDDLE EAST', 'Dubai', 4, Offset(985, 455)),
  ('SOUTHEAST ASIA', 'Makassar', 8, Offset(1185, 570)),
  ('ASIA', 'Tokyo', 9, Offset(1180, 135)),
  ('AUSTRALIA', 'Sydney', 11, Offset(1420, 475)),
];

/// Mode overview: peta dunia neon + kartu waktu. Ketuk untuk mode detail.
class OverviewMap extends StatefulWidget {
  const OverviewMap({super.key});
  @override
  State<OverviewMap> createState() => _OverviewMapState();
}

class _OverviewMapState extends State<OverviewMap>
    with SingleTickerProviderStateMixin {
  List<Path> land = [];
  List offsets = [];
  List quakes = [];
  bool? online;
  bool satelit = false;
  ({LatLng p, double zoom, bool pilih, bool lokasi})? fokus;

  /// Peta rinci dibuka di kotak yang sama, tanpa pindah halaman.
  void _buka(LatLng p, double zoom, {bool pilih = true, bool lokasi = false}) =>
      setState(() => fokus = (p: p, zoom: zoom, pilih: pilih, lokasi: lokasi));
  late final AnimationController anim;
  Timer? tick;

  @override
  void initState() {
    super.initState();
    _loadLand();
    _loadOffsets();
    _loadQuakes();
    anim = AnimationController(vsync: this, duration: const Duration(seconds: 3))
      ..repeat();
    tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (t.tick % 300 == 0) _loadQuakes();
      if (fokus == null && !satelit) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    anim.dispose();
    super.dispose();
  }

  Future<void> _loadLand() async {
    try {
      final j = jsonDecode(
          await rootBundle.loadString('assets/geo/countries.geojson'));
      final paths = <Path>[];
      for (final f in j['features']) {
        final g = f['geometry'];
        final polys =
            g['type'] == 'Polygon' ? [g['coordinates']] : g['coordinates'];
        for (final poly in polys) {
          final pts = [
            for (final c in poly[0])
              _xy((c[1] as num).toDouble(), (c[0] as num).toDouble())
          ];
          paths.add(Path()..addPolygon(pts, true));
        }
      }
      if (mounted) setState(() => land = paths);
    } catch (_) {/* kartu waktu tetap tampil */}
  }

  /// Selisih UTC yang benar (termasuk waktu musim panas).
  Future<void> _loadOffsets() async {
    try {
      final j = await getJson('api.open-meteo.com', '/v1/forecast', {
        'latitude':
            _regions.map((r) => cities[r.$2]!.latitude).join(','),
        'longitude':
            _regions.map((r) => cities[r.$2]!.longitude).join(','),
        'current': 'is_day',
        'timezone': 'auto',
      });
      if (mounted) setState(() => offsets = j);
    } catch (_) {/* pakai selisih cadangan */}
  }

  Future<void> _loadQuakes() async {
    try {
      final j = await getJson('earthquake.usgs.gov',
          '/earthquakes/feed/v1.0/summary/4.5_day.geojson', {});
      if (mounted) {
        setState(() {
          quakes = j['features'];
          online = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => online = false);
    }
  }

  String _quake(dynamic f) {
    final p = f['properties'];
    final t = DateTime.fromMillisecondsSinceEpoch(p['time'], isUtc: true);
    return 'M${(p['mag'] as num).toStringAsFixed(1)} · ${clock(t)} UTC\n${p['place']}';
  }

  Widget _card(int i) {
    final (name, city, fallback, at) = _regions[i];
    final p = cities[city]!;
    final ok = offsets.length == _regions.length;
    final off = ok
        ? (offsets[i]['utc_offset_seconds'] as num).toInt()
        : fallback * 3600;
    final t = local(off);
    final day = ok
        ? offsets[i]['current']['is_day'] == 1
        : t.hour >= 6 && t.hour < 18;
    final musim =
        p.latitude.abs() < 23.5 ? 'Tropis' : season(p.latitude, null);
    return Positioned(
      left: at.dx,
      top: at.dy,
      width: 170,
      child: GestureDetector(
        onTap: () => _buka(p, 15.5),
        child: box(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name,
                  style: const TextStyle(
                      color: pink, fontSize: 18, fontWeight: FontWeight.bold)),
              Text('${day ? '☀ SIANG' : '☾ MALAM'} · $city',
                  style: const TextStyle(color: cyan, fontSize: 13)),
              Text(clock(t),
                  style: const TextStyle(color: Colors.white, fontSize: 30)),
              Text('${date(t)} · ${utc(off)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Text('MUSIM\n${musim.toUpperCase()}',
                  style: const TextStyle(color: amber, fontSize: 13)),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var k = 0; k < 24; k++)
                  Container(
                      width: 3,
                      height: 4.0 + (k * 7 + i * 3) % 13,
                      margin: const EdgeInsets.only(right: 2),
                      color: day ? cyan : pink),
              ]),
            ]),
            day ? cyan : pink),
      ),
    );
  }

  static const _bulan = [
    'JAN', 'FEB', 'MAR', 'APR', 'MEI', 'JUN',
    'JUL', 'AGU', 'SEP', 'OKT', 'NOV', 'DES'
  ];

  String _musim(double lat) =>
      season(lat, null).replaceFirst('Musim ', '').toUpperCase();

  Widget _head(String title, String value, Color color) => SizedBox(
        height: 80,
        child: box(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: color, fontSize: 12)),
              Text(value,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: value.contains('\n') ? 18 : 28,
                      fontWeight: FontWeight.bold)),
            ]),
            color),
      );

  Widget _deco(double x, double y, String title, String value) => Positioned(
        left: x,
        top: y,
        width: 260,
        child: IgnorePointer(
          child: box(Text(value.isEmpty ? title : '$title\n$value',
              style: const TextStyle(color: cyan, fontSize: 13))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = fokus;
    if (f != null) {
      return Theme(
          data: ThemeData.dark(useMaterial3: true),
          child: MapPage(
              key: ValueKey(f),
              start: f.p,
              startZoom: f.zoom,
              pickStart: f.pilih,
              lokasi: f.lokasi,
              embedded: true,
              onDunia: () => setState(() => fokus = null)));
    }
    if (satelit) {
      return SatelitView(
          dasar: _WorldPainter(land),
          xy: _xy,
          onTutup: () => setState(() => satelit = false));
    }
    final u = DateTime.now().toUtc();
    final canvas = FittedBox(
      child: SizedBox(
        width: _w,
        height: _h,
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTapUp: (d) {
                final q = d.localPosition;
                _buka(LatLng(_north - q.dy / _h * (_north - _south),
                        q.dx / _w * 360 - 180),
                    5);
              },
              child: RepaintBoundary(
                  child: CustomPaint(painter: _WorldPainter(land))),
            ),
          ),
          Positioned.fill(
              child: IgnorePointer(
                  child: RepaintBoundary(
                      child: CustomPaint(painter: _NightPainter(u))))),
          Positioned.fill(
              child: IgnorePointer(
                  child: RepaintBoundary(
                      child: CustomPaint(
                          painter: _LivePainter(anim, quakes))))),
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                _head('DATE', '${u.day} ${_bulan[u.month - 1]} ${u.year}', cyan),
                _head('DAY', date(u).split(' ').first.toUpperCase(), pink),
                _head('UTC TIME', '${clock(u)} UTC', cyan),
                _head('SEASON', 'NORTH ${_musim(45)}\nSOUTH ${_musim(-45)}', pink),
              ]),
            ),
          ),
          // Semua panel ini berisi data gempa asli dari USGS.
          _deco(20, 15, 'EARTHQUAKES 24H · M4.5+',
              online == false ? 'Offline' : online == null ? 'Loading...' : '${quakes.length} events'),
          if (quakes.isNotEmpty) ...[
            _deco(
                1320,
                15,
                'STRONGEST',
                _quake(quakes.reduce((a, b) =>
                    (a['properties']['mag'] as num) >=
                            (b['properties']['mag'] as num)
                        ? a
                        : b))),
            _deco(45, 395, 'LATEST', _quake(quakes.first)),
          ],
          _deco(20, 850, 'SOURCE: USGS', ''),
          _deco(690, 850, 'WORLD MAP // LIVE OVERVIEW', ''),
          for (var i = 0; i < _regions.length; i++) _card(i),
        ]),
      ),
    );
    final asal = cities['Makassar']!;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AspectRatio(aspectRatio: _w / _h, child: canvas),
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton.icon(
            onPressed: () => setState(() => satelit = true),
            icon: const Icon(Icons.satellite_alt, color: cyan),
            label: const Text('Satelit negara')),
        TextButton.icon(
            onPressed: () => _buka(const LatLng(0, 117), 3, pilih: false),
            icon: const Icon(Icons.add, color: cyan),
            label: const Text('Perbesar')),
        TextButton.icon(
            onPressed: () => _buka(asal, 3, pilih: false, lokasi: true),
            icon: const Icon(Icons.my_location, color: cyan),
            label: const Text('Lokasiku')),
      ]),
    ]);
  }
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.land);
  final List<Path> land;

  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xff050b18));
    final grid = Paint()..color = const Color(0x2239d5ff);
    for (var x = 0.0; x <= _w; x += 80) {
      c.drawLine(Offset(x, 0), Offset(x, _h), grid);
    }
    for (var y = 0.0; y <= _h; y += 80) {
      c.drawLine(Offset(0, y), Offset(_w, y), grid);
    }
    final fill = Paint()..color = const Color(0xff0d2746);
    final dot = Paint()
      ..color = const Color(0x9939d5ff)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = const Color(0x8839d5ff)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xffa6ecff);
    final all = Path();
    for (final p in land) {
      all.addPath(p, Offset.zero);
    }
    c.drawPath(all, glow);
    final west = Path();
    for (final p in land) {
      final o = p.getBounds().center;
      if (o.dx < 670 && o.dy > 220) west.addPath(p, Offset.zero);
    }
    c.drawPath(
        west,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..color = const Color(0xccff5470)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawPath(all, fill);
    c.save();
    c.clipPath(all);
    c.drawPoints(
        ui.PointMode.points,
        [
          for (var x = 0.0; x < _w; x += 7)
            for (var y = 0.0; y < _h; y += 7) Offset(x, y)
        ],
        dot);
    c.restore();
    c.drawPath(all, edge);

    for (final p in cities.values) {
      final q = _xy(p.latitude, p.longitude);
      c.drawCircle(
          q,
          60,
          Paint()
            ..shader = ui.Gradient.radial(
                q, 60, const [Color(0x77ff5470), Color(0x00ff5470)]));
    }
    // Garis hiasan, bukan data jaringan nyata.
    final hub = _xy(51.51, -0.13);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xbbff5470);
    final spark = Paint()
      ..color = pink
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 8);
    for (final p in cities.values) {
      final q = _xy(p.latitude, p.longitude);
      final m = (hub + q) / 2;
      c.drawPath(
          Path()
            ..moveTo(hub.dx, hub.dy)
            ..quadraticBezierTo(m.dx, m.dy - (q - hub).distance / 4, q.dx, q.dy),
          line);
      c.drawCircle(q, 5, spark);
    }
  }

  @override
  bool shouldRepaint(_WorldPainter old) => old.land != land;
}

class _NightPainter extends CustomPainter {
  _NightPainter(this.t);
  final DateTime t;

  @override
  void paint(Canvas c, Size size) {
    // Posisi matahari dari jam UTC (pendekatan astronomi sederhana).
    final n = t.difference(DateTime.utc(t.year)).inDays + 1;
    var decl = -23.44 * pi / 180 * cos(2 * pi * (n + 10) / 365);
    if (decl.abs() < 1e-4) decl = 1e-4;
    final b = 2 * pi * (n - 81) / 364;
    final eot = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b);
    final sun = -15 * (t.hour + t.minute / 60 - 12 + eot / 60);
    final edge = decl > 0 ? _h + 60 : -60.0;
    final path = Path()..moveTo(-70, edge);
    for (var lon = -195.0; lon <= 195; lon += 5) {
      final lat = atan(-cos((lon - sun) * pi / 180) / tan(decl)) * 180 / pi;
      final q = _xy(lat, lon);
      path.lineTo(q.dx, q.dy);
    }
    path
      ..lineTo(_w + 70, edge)
      ..close();
    c.clipRect(Offset.zero & size);
    c.drawPath(
        path,
        Paint()
          ..color = const Color(0x99000006)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20));
  }

  @override
  bool shouldRepaint(_NightPainter old) => old.t.minute != t.minute;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.anim, this.quakes) : super(repaint: anim);
  final Animation<double> anim;
  final List quakes;

  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    final hub = _xy(51.51, -0.13), v = anim.value;
    void ring(Offset q, double r, Color color) => c.drawCircle(
        q,
        r + 20 * v,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withAlpha(((1 - v) * 255).round()));

    var i = 0;
    for (final p in cities.values) {
      final q = _xy(p.latitude, p.longitude);
      ring(q, 5, pink);
      final m = (hub + q) / 2;
      final k = Offset(m.dx, m.dy - (q - hub).distance / 4);
      final t = (v + i++ * .17) % 1;
      c.drawCircle(
          hub * ((1 - t) * (1 - t)) + k * (2 * (1 - t) * t) + q * (t * t),
          4,
          Paint()
            ..color = Colors.white
            ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6));
    }
    for (final f in quakes) {
      final g = f['geometry']['coordinates'];
      final q = _xy((g[1] as num).toDouble(), (g[0] as num).toDouble());
      final r = 3 + ((f['properties']['mag'] as num).toDouble() - 4.5) * 3;
      c.drawCircle(q, max(3.0, r), Paint()..color = amber);
      ring(q, r, amber);
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.quakes != quakes;
}
