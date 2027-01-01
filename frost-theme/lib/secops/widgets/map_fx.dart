// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/palette.dart';

// ───────────────────────── HUD: grid, vignet, bingkai sudut, garis pindai ─────────────────────────
class HudOverlay extends StatefulWidget {
  const HudOverlay({super.key});
  @override
  State<HudOverlay> createState() => _HudOverlayState();
}

class _HudOverlayState extends State<HudOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) =>
              CustomPaint(size: Size.infinite, painter: _HudPainter(_c.value)),
        ),
      );
}

class _HudPainter extends CustomPainter {
  final double t;
  _HudPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final full = Offset.zero & size;

    // grid tipis
    final grid = Paint()
      ..color = Colors.white.withOpacity(.035)
      ..strokeWidth = 1;
    for (var x = 0.0; x < w; x += 44) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
    }
    for (var y = 0.0; y < h; y += 44) {
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }

    // vignet kiri & bawah (tempat panel angka)
    canvas.drawRect(
        full,
        Paint()
          ..shader = LinearGradient(
            colors: [P.tone(const Color(0xE6040A12)), P.tone(const Color(0x99040A12)), P.tone(const Color(0x00040A12))],
            stops: [0, .45, 1],
          ).createShader(Rect.fromLTWH(0, 0, w * .42, h)));
    canvas.drawRect(
        Rect.fromLTWH(0, h * .62, w, h * .38),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [P.tone(const Color(0x00040A12)), P.tone(const Color(0xD9040A12))],
          ).createShader(Rect.fromLTWH(0, h * .62, w, h * .38)));

    // garis pindai vertikal
    final x = w * t;
    canvas.drawRect(
        Rect.fromLTWH(x - 14, 0, 28, h),
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withOpacity(0),
            P.tone(const Color(0xFFBFE9FF)).withOpacity(.38),
            Colors.white.withOpacity(0),
          ]).createShader(Rect.fromLTWH(x - 14, 0, 28, h)));
    canvas.drawLine(Offset(x, 0), Offset(x, h),
        Paint()..color = P.tone(const Color(0xFFDDF4FF)).withOpacity(.55)..strokeWidth = 1.2);

    // bingkai sudut
    final br = Paint()
      ..color = P.cyan.withOpacity(.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const i = 8.0, l = 22.0;
    void corner(double cx, double cy, double dx, double dy) {
      canvas.drawPath(
          ui.Path()
            ..moveTo(cx, cy + dy * l)
            ..lineTo(cx, cy)
            ..lineTo(cx + dx * l, cy),
          br);
    }

    corner(i, i, 1, 1);
    corner(w - i, i, -1, 1);
    corner(i, h - i, 1, -1);
    corner(w - i, h - i, -1, -1);
  }

  @override
  bool shouldRepaint(_HudPainter o) => o.t != t;
}
