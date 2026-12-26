import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/palette.dart';

typedef _V = (double, double, double);

_V _vec(double lat, double lng) {
  final a = lat * pi / 180, o = lng * pi / 180;
  return (cos(a) * sin(o), sin(a), cos(a) * cos(o));
}

/// Cincin negara sebagai vektor 3D, titik yang terlalu rapat dibuang.
List<(String, List<_V>)> _parseRings(String src) {
  final out = <(String, List<_V>)>[];
  for (final f in (jsonDecode(src)['features'] as List)) {
    final p = (f['properties'] ?? {}) as Map;
    final iso = (p['ADM0_A3'] ?? p['ISO_A3'] ?? p['iso_a3'] ?? f['id'] ?? '').toString();
    final g = f['geometry'];
    if (g == null) continue;
    final polys = g['type'] == 'Polygon' ? [g['coordinates']] : g['coordinates'] as List;
    for (final poly in polys) {
      final ring = <_V>[];
      double? x, y;
      for (final c in poly[0] as List) {
        final lng = (c[0] as num).toDouble(), lat = (c[1] as num).toDouble();
        if (x != null && (lng - x).abs() + (lat - y!).abs() < .7) continue;
        x = lng;
        y = lat;
        ring.add(_vec(lat, lng));
      }
      if (ring.length > 3) out.add((iso, ring));
    }
  }
  return out;
}

/// Kota asal/tujuan untuk animasi (ilustrasi, bukan data intelijen nyata).
const _cities = <(double, double)>[
  (55.7, 37.6), (39.9, 116.4), (40.7, -74.0), (51.5, -.1), (-23.5, -46.6),
  (28.6, 77.2), (35.7, 139.7), (52.5, 13.4), (6.5, 3.4), (-33.9, 151.2),
  (35.7, 51.4), (37.6, 127.0), (19.4, -99.1), (-26.2, 28.0), (43.7, -79.4),
  (1.3, 103.8), (25.2, 55.3), (48.9, 2.3), (37.8, -122.4),
];

class ThreatGlobe extends StatefulWidget {
  final List<(double, double)> pins;

  /// Posisi asli perangkat; menggantikan penanda tetap [myPin].
  final (double, double)? me;

  /// Indeks pin wilayah yang tidak digambar karena diwakili [me].
  static const myPin = 0;
  final int? selected;
  final double zoom;
  final int viewSeq;
  final bool drag, waves;
  final double? Function(String iso) valueOf;
  final Color Function(double v) colorOf;
  final ValueChanged<int> onSelect;
  final List<(double, double, double, double)> flows;
  const ThreatGlobe(
      {super.key,
      required this.pins,
      this.me,
      required this.selected,
      required this.zoom,
      required this.viewSeq,
      required this.drag,
      required this.waves,
      required this.valueOf,
      required this.colorOf,
      required this.onSelect,
      this.flows = const []});
  @override
  State<ThreatGlobe> createState() => _ThreatGlobeState();
}

class _ThreatGlobeState extends State<ThreatGlobe> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 60));
  List<(String, List<_V>)> _rings = const [];
  double _lng = 70, _lat = 15, _spin = 0, _last = 0;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      final d = (_c.value - _last + 1) % 1;
      _last = _c.value;
      if (!widget.drag && widget.selected == null) _spin += d * 360;
    });
    _c.repeat();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await rootBundle.loadString('assets/geo/countries.geojson');
      final r = await compute(_parseRings, s);
      if (mounted) setState(() => _rings = r);
    } catch (_) {
      // Tanpa asset, globe tetap tampil dengan grid saja.
    }
  }

  @override
  void didUpdateWidget(ThreatGlobe old) {
    super.didUpdateWidget(old);
    final i = widget.selected;
    if (i != null && i != old.selected) {
      final target = i == ThreatGlobe.myPin ? widget.me ?? widget.pins[i] : widget.pins[i];
      _lat = target.$1;
      _lng = target.$2;
      _spin = 0;
    } else if (old.viewSeq != widget.viewSeq && widget.zoom == 1) {
      _lat = 15;
      _lng = 70;
      _spin = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        _Painter painter() => _Painter(this, size);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final p = painter();
            for (var i = 0; i < widget.pins.length; i++) {
              if (i == ThreatGlobe.myPin) continue;
              final q = p.project(_vec(widget.pins[i].$1, widget.pins[i].$2));
              if (q.$2 > 0 && (q.$1 - d.localPosition).distance < 24) {
                widget.onSelect(i);
                return;
              }
            }
          },
          onPanUpdate: widget.drag
              ? (d) => setState(() {
                    _lng -= d.delta.dx * .4;
                    _lat = (_lat + d.delta.dy * .4).clamp(-70.0, 70.0);
                  })
              : null,
          child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => CustomPaint(size: size, painter: painter())),
        );
      });
}

class _Painter extends CustomPainter {
  final _ThreatGlobeState s;
  final Offset o;
  final double r, t, a, b;
  _Painter(this.s, Size size)
      : o = size.center(Offset.zero),
        r = size.shortestSide * .42 * s.widget.zoom.clamp(.6, 3.0),
        t = s._c.value * 60,
        a = (s._lng + s._spin) * pi / 180,
        b = s._lat * pi / 180;

  /// Proyeksi ortografis: posisi layar dan kedalaman (z > 0 = sisi depan).
  (Offset, double) project(_V v, [double h = 1]) {
    final x = v.$1 * cos(a) - v.$3 * sin(a);
    final z0 = v.$1 * sin(a) + v.$3 * cos(a);
    final y = v.$2 * cos(b) - z0 * sin(b);
    final z = v.$2 * sin(b) + z0 * cos(b);
    return (o + Offset(x * r * h, -y * r * h), z * h);
  }

  void _line(Canvas c, List<_V> pts, Paint p, [List<double>? h]) {
    final path = ui.Path();
    var pen = false;
    for (var i = 0; i < pts.length; i++) {
      final q = project(pts[i], h?[i] ?? 1);
      final vis = q.$2 > 0 || (h != null && (q.$1 - o).distance > r);
      if (vis) {
        pen ? path.lineTo(q.$1.dx, q.$1.dy) : path.moveTo(q.$1.dx, q.$1.dy);
      }
      pen = vis;
    }
    c.drawPath(path, p);
  }

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = w
    ..color = c;

  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    final disc = Rect.fromCircle(center: o, radius: r);

    // atmosfer
    c.drawCircle(
        o,
        r * 1.18,
        Paint()
          ..shader = ui.Gradient.radial(o, r * 1.18, [
            P.cyan.withOpacity(0),
            P.cyan.withOpacity(.45),
            P.cyan.withOpacity(0),
          ], const [.8, .85, 1]));
    // laut cembung: sumber cahaya di kiri atas
    c.drawCircle(
        o,
        r,
        Paint()
          ..shader = ui.Gradient.radial(o + Offset(-r * .35, -r * .4), r * 1.6,
              [P.tone(const Color(0xFF12466B)), P.tone(const Color(0xFF01060D))]));

    final grid = _stroke(P.cyan.withOpacity(.14), .7);
    for (var lat = -60; lat <= 60; lat += 30) {
      _line(c, [for (var l = 0; l <= 360; l += 6) _vec(lat.toDouble(), l.toDouble())], grid);
    }
    for (var lng = 0; lng < 360; lng += 30) {
      _line(c, [for (var l = -84; l <= 84; l += 6) _vec(l.toDouble(), lng.toDouble())], grid);
    }

    // negara; titik di sisi belakang ditempelkan ke tepi bola
    for (final (iso, ring) in s._rings) {
      var front = false;
      final pts = <Offset>[];
      for (final v in ring) {
        final q = project(v);
        if (q.$2 > 0) {
          front = true;
          pts.add(q.$1);
        } else {
          final d = q.$1 - o;
          pts.add(o + d / max(d.distance, .001) * r);
        }
      }
      if (!front) continue;
      final path = ui.Path()..addPolygon(pts, true);
      final val = s.widget.valueOf(iso);
      final col = val == null ? P.cyan : s.widget.colorOf(val);
      c.drawPath(path, Paint()..color = col.withOpacity(val == null ? .13 : .6));
      c.drawPath(path, _stroke(col.withOpacity(.65), .6));
    }

    // bayangan tepi agar terlihat bulat
    c.drawCircle(
        o,
        r,
        Paint()
          ..shader = ui.Gradient.radial(o + Offset(-r * .25, -r * .3), r * 1.35,
              [const Color(0x22FFFFFF), const Color(0x00000000), const Color(0xCC000000)],
              const [0, .5, 1]));
    // sapuan radar
    c.drawCircle(
        o,
        r,
        Paint()
          ..shader = SweepGradient(
            colors: [P.cyan.withOpacity(0), P.cyan.withOpacity(.22), P.cyan.withOpacity(0)],
            stops: const [0, .18, .181],
            transform: GradientRotation(t * pi / 3),
          ).createShader(disc));

    s.widget.waves ? _waves(c) : _flows(c);

    // penanda wilayah
    for (var i = 0; i < s.widget.pins.length; i++) {
      if (i == ThreatGlobe.myPin) continue;
      final q = project(_vec(s.widget.pins[i].$1, s.widget.pins[i].$2));
      if (q.$2 <= 0) continue;
      final on = s.widget.selected == i;
      final k = on ? P.orange : P.cyan;
      c.drawCircle(q.$1, 2.5, Paint()..color = Colors.white);
      c.drawCircle(q.$1, on ? 11 : 6, _stroke(k, 1.2));
    }

    // lokasi saya: hijau = GPS asli, oranye = perkiraan (Jakarta) selama GPS belum terbaca
    final me = s.widget.me;
    final here = me ?? s.widget.pins[ThreatGlobe.myPin];
    final hq = project(_vec(here.$1, here.$2));
    if (hq.$2 > 0) {
      final k = me != null ? P.green : P.orange;
      for (var i = 0; i < 3; i++) {
        final pulse = (t * .8 + i / 3) % 1;
        c.drawCircle(hq.$1, 6 + pulse * 22, _stroke(k.withOpacity(1 - pulse), 2));
      }
      c.drawCircle(hq.$1, 5, Paint()..color = k);
      c.drawCircle(hq.$1, 5, _stroke(Colors.white, 1.5));
    }

    // cincin instrumen
    c.drawCircle(o, r * 1.11, _stroke(P.cyan.withOpacity(.3), 1));
    for (var i = 0; i < 90; i++) {
      final g = i * pi / 45 + t * pi / 90;
      final d = Offset(cos(g), sin(g));
      c.drawLine(o + d * r * 1.11, o + d * r * (i % 5 == 0 ? 1.16 : 1.13),
          _stroke(P.cyan.withOpacity(i % 5 == 0 ? .7 : .3), 1));
    }
  }

  /// Gelombang menyebar di permukaan bola dari titik-titik di seluruh dunia.
  void _waves(Canvas c) {
    // Data nyata: gelombang muncul di titik asal; selain itu di kota contoh.
    final src = s.widget.flows.isEmpty
        ? [for (var i = 0; i < _cities.length; i += 2) _cities[i]]
        : [for (final f in s.widget.flows.take(12)) (f.$1, f.$2)];
    for (var i = 0; i < src.length; i++) {
      final (lat, lng) = src[i];
      final v = _vec(lat, lng), la = lat * pi / 180, lo = lng * pi / 180;
      final e = (cos(lo), 0.0, -sin(lo));
      final n = (-sin(la) * sin(lo), cos(la), -sin(la) * cos(lo));
      final col = i % 4 == 0 ? P.orange : P.cyan;
      for (var k = 0; k < 3; k++) {
        final p = (t * .28 + i * .137 + k / 3) % 1;
        final rad = .02 + p * .4;
        _V at(double g) {
          final ce = cos(rad), se = sin(rad) * cos(g), sn = sin(rad) * sin(g);
          return (
            v.$1 * ce + e.$1 * se + n.$1 * sn,
            v.$2 * ce + e.$2 * se + n.$2 * sn,
            v.$3 * ce + e.$3 * se + n.$3 * sn
          );
        }

        _line(c, [for (var j = 0; j <= 36; j++) at(j * pi / 18)],
            _stroke(col.withOpacity((1 - p) * .85), 2.2 * (1 - p) + .5));
      }
    }
  }

  /// Arus antar kota yang menyebar ke segala arah, tanpa satu target tetap.
  void _flows(Canvas c) {
    final real = s.widget.flows;
    final count = real.isEmpty ? 16 : min(real.length, 40);
    for (var i = 0; i < count; i++) {
      final clock = t * .22 + i * .173;
      final rnd = Random(i * 997 + clock.floor());
      final from = rnd.nextInt(_cities.length);
      final to = (from + 1 + rnd.nextInt(_cities.length - 1)) % _cities.length;
      final (aLat, aLng, bLat, bLng) = real.isEmpty
          ? (_cities[from].$1, _cities[from].$2, _cities[to].$1, _cities[to].$2)
          : real[i];
      final u = _vec(aLat, aLng);
      final w = _vec(bLat, bLng);
      final head = (clock % 1) * 1.4;
      final pts = <_V>[], hs = <double>[];
      for (var j = 0; j <= 30; j++) {
        final f = (head - .4 + j / 75).clamp(0.0, 1.0);
        final m = (
          u.$1 + (w.$1 - u.$1) * f,
          u.$2 + (w.$2 - u.$2) * f,
          u.$3 + (w.$3 - u.$3) * f
        );
        final len = max(sqrt(m.$1 * m.$1 + m.$2 * m.$2 + m.$3 * m.$3), .001);
        pts.add((m.$1 / len, m.$2 / len, m.$3 / len));
        hs.add(1 + sin(pi * f) * .22);
      }
      final col = i % 3 == 0 ? P.orange : P.cyan;
      _line(c, pts, _stroke(col.withOpacity(.22), 6), hs);
      _line(c, pts, _stroke(col, 1.4), hs);
    }
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
