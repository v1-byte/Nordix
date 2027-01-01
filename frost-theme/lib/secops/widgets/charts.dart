// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/palette.dart';
import '../core/threat_level.dart';
import 'common.dart';

class ListTween extends Tween<List<double>> {
  ListTween({required List<double> super.begin, required List<double> super.end});
  @override
  List<double> lerp(double t) => [
        for (var i = 0; i < end!.length; i++)
          (i < begin!.length ? begin![i] : end![i]) +
              (end![i] - (i < begin!.length ? begin![i] : end![i])) * t
      ];
}

// ───────────────────────── Gauge ─────────────────────────
class GaugeWidget extends StatelessWidget {
  final double val;
  const GaugeWidget({super.key, required this.val});

  @override
  Widget build(BuildContext context) => Column(children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 112),
          child: AspectRatio(
            aspectRatio: 1,
            child: Semantics(
              label: 'Skor keamanan ${val.round()} persen, ${levelLabel(levelFor(val)).toLowerCase()}',
              child: Stack(children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: val, end: val),
                    duration: const Duration(milliseconds: 850),
                    curve: kEase,
                    builder: (_, v, __) => CustomPaint(painter: _GaugePainter(v)),
                  ),
                ),
                // FittedBox: teks tengah mengecil sendiri bila skala teks sistem
                // besar, sehingga tidak keluar dari lubang gauge.
                Positioned.fill(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: .62,
                      heightFactor: .62,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${val.round()}', style: cond(32, h: 1)),
                            Text('DARI 100',
                                style: tx(7.5, color: P.dim, w: FontWeight.w700, ls: 1.5)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Builder(builder: (context) {
          final lvl = levelFor(val);
          final col = switch (lvl) {
            ThreatLevel.aman => P.green,
            ThreatLevel.waspada => P.warn,
            ThreatLevel.tinggi => P.red,
          };
          return Text(levelLabel(lvl),
              textAlign: TextAlign.center,
              maxLines: 2,
              style: tx(9, color: col, w: FontWeight.w700, ls: 0.5));
        }),
      ]);
}

class _GaugePainter extends CustomPainter {
  final double v;
  _GaugePainter(this.v);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 118;
    final c = Offset(59 * k, 59 * k);
    final col = switch (levelFor(v)) {
      ThreatLevel.aman => P.green,
      ThreatLevel.waspada => P.warn,
      ThreatLevel.tinggi => P.red,
    };
    Paint line(Color color, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * k
      ..color = color;
    Offset at(double a, double r) => c + Offset(cos(a), sin(a)) * r * k;

    canvas.drawCircle(c, 40 * k, Paint()..color = P.panel2);
    canvas.drawCircle(c, 40 * k, line(P.cyan.withOpacity(.35), 1));
    canvas.drawCircle(c, 58 * k, line(P.cyan.withOpacity(.18), .8));

    // 45 segmen menyala sesuai skor
    const n = 45;
    final lit = (n * (v / 100).clamp(0.0, 1.0)).round();
    for (var i = 0; i < n; i++) {
      final a = .75 * pi + 1.5 * pi * i / (n - 1);
      final on = i < lit;
      if (on) {
        canvas.drawLine(at(a, 44), at(a, 54),
            line(col.withOpacity(.7), 3.4)..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * k));
      }
      canvas.drawLine(at(a, 44), at(a, 54), line(on ? col : P.cyan.withOpacity(.16), 2.4));
    }
    // jarum penunjuk
    final a = .75 * pi + 1.5 * pi * (v / 100).clamp(0.0, 1.0);
    canvas.drawLine(at(a, 34), at(a, 58), line(Colors.white, 1.6));
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.v != v;
}

// ───────────────────────── Donut ─────────────────────────
class DonutWidget extends StatelessWidget {
  final List<double> data;
  final double size;
  final String center, sub;
  const DonutWidget(
      {super.key,
      required this.data,
      required this.size,
      required this.center,
      required this.sub});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Semantics(
          label: 'Donut jenis serangan',
          child: Stack(children: [
            Positioned.fill(
              child: TweenAnimationBuilder<List<double>>(
                tween: ListTween(begin: data, end: data),
                duration: const Duration(milliseconds: 850),
                curve: kEase,
                builder: (_, v, __) => CustomPaint(painter: _DonutPainter(v)),
              ),
            ),
            Positioned.fill(
              child: Center(
                child: FractionallySizedBox(
                  widthFactor: .58,
                  heightFactor: .58,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(center, style: cond(19, color: P.orange, h: 1)),
                        Text(sub,
                            style: tx(6.5, color: P.dim, w: FontWeight.w700, ls: 0.9)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _DonutPainter extends CustomPainter {
  final List<double> d;
  _DonutPainter(this.d);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 92;
    final c = Offset(46 * k, 46 * k);
    final rect = Rect.fromCircle(center: c, radius: 34 * k);
    Paint p(Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13 * k
      ..color = col;

    canvas.drawCircle(c, 34 * k, p(P.tone(const Color(0x335A96C8))));
    for (var i = 0; i < 60; i++) {
      final a = i * pi / 30, u = Offset(cos(a), sin(a));
      canvas.drawLine(
          c + u * (43 * k),
          c + u * ((i % 5 == 0 ? 46 : 44.5) * k),
          Paint()
            ..strokeWidth = k
            ..color = P.cyan.withOpacity(i % 5 == 0 ? .8 : .3));
    }

    final colors = [P.orange, P.cyan, P.teal];
    var acc = 0.0;
    for (var i = 0; i < 3; i++) {
      final a = -pi / 2 + 2 * pi * acc / 100 + .035;
      final sw = max(2 * pi * d[i] / 100 - .07, 0.0);
      canvas.drawArc(rect, a, sw, false,
          p(colors[i].withOpacity(.6))..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * k));
      canvas.drawArc(rect, a, sw, false, p(colors[i]));
      acc += d[i];
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.d != d;
}

// ───────────────────────── Pie ─────────────────────────
class PieWidget extends StatelessWidget {
  final List<double> data;
  final double size;
  const PieWidget({super.key, required this.data, required this.size});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Semantics(
          label: 'Pie arah trafik',
          child: ClipOval(
            child: TweenAnimationBuilder<List<double>>(
              tween: ListTween(begin: data, end: data),
              duration: const Duration(milliseconds: 850),
              curve: kEase,
              builder: (_, v, __) => CustomPaint(painter: _PiePainter(v)),
            ),
          ),
        ),
      );
}

class _PiePainter extends CustomPainter {
  final List<double> d;
  _PiePainter(this.d);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 92;
    final rect = Rect.fromCircle(center: Offset(46 * k, 46 * k), radius: 40 * k);
    final colors = [P.orange, P.cyan, P.steel];
    var acc = 0.0;
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(rect, -pi / 2 + 2 * pi * acc / 100, 2 * pi * d[i] / 100,
          true, Paint()..color = colors[i]);
      acc += d[i];
    }
    // cincin dan garis bidik gaya radar
    final c = rect.center, r = rect.width / 2;
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = k
      ..color = P.panel.withOpacity(.75);
    for (final f in [.35, .68, 1.0]) {
      canvas.drawCircle(c, r * f, g);
    }
    canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), g);
    canvas.drawLine(c - Offset(0, r), c + Offset(0, r), g);
    canvas.drawCircle(c, r + 3 * k, g..color = P.cyan.withOpacity(.7));
  }

  @override
  bool shouldRepaint(_PiePainter o) => o.d != d;
}

// ───────────────────────── Bars ─────────────────────────
class BarsRow extends StatelessWidget {
  final List<double> values;
  final double height, gap, radius;
  final bool clampMin;
  final BoxDecoration Function(double v, int i) deco;
  const BarsRow(
      {super.key,
      required this.values,
      required this.height,
      required this.gap,
      required this.radius,
      required this.deco,
      this.clampMin = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: values[i], end: values[i]),
                  duration: const Duration(milliseconds: 750),
                  curve: kEase,
                  builder: (_, v, __) => FractionallySizedBox(
                    heightFactor:
                        ((clampMin ? v.clamp(6.0, 100.0) : v) / 100).clamp(0.0, 1.0),
                    child: CustomPaint(
                      foregroundPainter: SegmentPainter(vertical: true),
                      child: Container(decoration: deco(values[i], i)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );
}

BoxDecoration _barDeco(List<Color> colors, List<double>? stops, Color glow,
        double blur, double radius) =>
    BoxDecoration(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops),
      boxShadow: [BoxShadow(color: glow, blurRadius: blur)],
    );

BoxDecoration trafficBar(double v, int i) => i % 4 == 3
    ? _barDeco([P.tone(const Color(0xFFFFC266)), P.orange], null,
        P.orange.withOpacity(.6), 6, 2)
    : _barDeco([P.tone(const Color(0xFF8FDCFB)), P.cyan], null, P.cyan.withOpacity(.6), 6, 2);

BoxDecoration bigBar(double v, int i) => v > 78
    ? _barDeco(
        [P.tone(const Color(0xFFFFE7C2)), P.tone(const Color(0xFFFFB03A)), P.orange, P.tone(const Color(0xFFC46A00))],
        const [0, .4, .7, 1],
        P.orange.withOpacity(.85),
        14,
        3)
    : _barDeco([P.tone(const Color(0xFFFFD9A8)), P.orange, P.tone(const Color(0xFFB85E00))],
        const [0, .55, 1], P.orange.withOpacity(.4), 7, 3);

BoxDecoration smallBar(double v, int i) => i % 2 == 1
    ? _barDeco([P.tone(const Color(0xFF8FDCFB)), P.cyan, P.tone(const Color(0xFF146C94))],
        const [0, .6, 1], P.cyan.withOpacity(.5), 7, 3)
    : _barDeco([P.tone(const Color(0xFFFFC266)), P.orange, P.tone(const Color(0xFFA64E00))],
        const [0, .6, 1], P.orange.withOpacity(.5), 7, 3);

/// Celah LED di atas batang sehingga tampak bersegmen.
class SegmentPainter extends CustomPainter {
  final bool vertical;
  SegmentPainter({this.vertical = false});

  @override
  void paint(Canvas canvas, Size size) {
    final gap = Paint()..color = P.panel;
    final len = vertical ? size.height : size.width;
    for (var d = 4.0; d < len; d += 5) {
      canvas.drawRect(
          vertical
              ? Rect.fromLTWH(0, size.height - d - 1, size.width, 1.2)
              : Rect.fromLTWH(d, 0, 1.2, size.height),
          gap);
    }
  }

  @override
  bool shouldRepaint(SegmentPainter o) => false;
}
