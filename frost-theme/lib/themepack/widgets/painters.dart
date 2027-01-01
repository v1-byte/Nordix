import 'dart:math';

import 'package:flutter/material.dart';

/// Titik pada jarak [r] dari [c]; [turn] 0..1 searah jarum jam dari angka 12.
Offset polar(Offset c, double r, double turn) =>
    c + Offset(sin(turn * 2 * pi) * r, -cos(turn * 2 * pi) * r);

double hourTurn(DateTime t) => (t.hour % 12 + t.minute / 60) / 12;
double minuteTurn(DateTime t) => (t.minute + t.second / 60) / 60;
double secondTurn(DateTime t) => t.second / 60;

void hand(Canvas canvas, Offset c, double turn, double length, double width, Color color,
    {double tail = 0}) {
  canvas.drawLine(
    polar(c, -tail, turn),
    polar(c, length, turn),
    Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round,
  );
}

/// Pelukis sekali pakai dari sebuah fungsi.
class Draw extends CustomPainter {
  Draw(this.draw, {this.key});
  final void Function(Canvas canvas, Size size) draw;
  final Object? key;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(Draw old) => old.key != key;
}

Shader verticalShader(Rect rect, Color top, Color bottom) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [top, bottom],
    ).createShader(rect);

/// Siluet orang (ikon Profil).
void drawPerson(Canvas canvas, Size s, Color top, Color bottom) {
  final paint = Paint()..shader = verticalShader(Offset.zero & s, top, bottom);
  canvas.drawCircle(Offset(s.width / 2, s.height * .26), s.height * .25, paint);
  final body = Path()
    ..moveTo(0, s.height)
    ..cubicTo(0, s.height * .72, s.width * .25, s.height * .57, s.width / 2, s.height * .57)
    ..cubicTo(s.width * .75, s.height * .57, s.width, s.height * .72, s.width, s.height)
    ..close();
  canvas.drawPath(body, paint);
}
