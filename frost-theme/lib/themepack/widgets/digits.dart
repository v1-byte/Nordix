import 'package:flutter/material.dart';

/// Huruf & angka gaya LCD 14 segmen.
const _glyphs = <String, String>{
  '0': 'a b c d e f', '1': 'b c', '2': 'a b g1 g2 e d', '3': 'a b c d g1 g2',
  '4': 'f g1 g2 b c', '5': 'a f g1 g2 c d', '6': 'a f e d c g1 g2', '7': 'a b c',
  '8': 'a b c d e f g1 g2', '9': 'a b c d f g1 g2', '-': 'g1 g2',
  'A': 'e f a b c g1 g2', 'B': 'a b c d i l g2', 'C': 'a f e d', 'D': 'a b c d i l',
  'E': 'a f e d g1 g2', 'F': 'a f e g1', 'G': 'a f e d c g2', 'H': 'f e b c g1 g2',
  'I': 'a d i l', 'J': 'b c d e', 'L': 'f e d', 'M': 'f e b c h j', 'N': 'f e b c h m',
  'O': 'a b c d e f', 'P': 'a b f e g1 g2', 'R': 'a b f e g1 g2 m', 'S': 'a f g1 g2 c d',
  'T': 'a i l', 'U': 'f e d c b', 'V': 'f e k j', 'W': 'f e b c k m', 'Y': 'h j l',
};

class SegmentText extends StatelessWidget {
  const SegmentText(
    this.text, {
    super.key,
    required this.height,
    required this.color,
    this.cell = 0.55,
    this.gap = 0.22,
    this.slant = 0.08,
  });

  final String text;
  final Color color;
  final double height, cell, gap, slant;

  static const colon = 0.155;

  @override
  Widget build(BuildContext context) {
    var width = slant * height;
    for (final ch in text.split('')) {
      width += (ch == ' ' ? cell * 0.7 : (ch == ':' ? colon : cell) + gap) * height;
    }
    width -= gap * height;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CustomPaint(
          size: Size(width, height),
          painter: _SegmentPainter(text, color, cell, gap, slant),
        ),
      ),
    );
  }
}

class _SegmentPainter extends CustomPainter {
  _SegmentPainter(this.text, this.color, this.cell, this.gap, this.slant);
  final String text;
  final Color color;
  final double cell, gap, slant;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = cell * h;
    final t = h * 0.12;
    final paint = Paint()..color = color;
    canvas.translate(slant * h, 0);
    canvas.skew(-slant, 0);

    final l = t / 2, r = w - t / 2, top = t / 2, bot = h - t / 2;
    final mx = w / 2, my = h / 2;
    final lines = <String, List<Offset>>{
      'a': [Offset(l, top), Offset(r, top)],
      'b': [Offset(r, top), Offset(r, my)],
      'c': [Offset(r, my), Offset(r, bot)],
      'd': [Offset(l, bot), Offset(r, bot)],
      'e': [Offset(l, my), Offset(l, bot)],
      'f': [Offset(l, top), Offset(l, my)],
      'g1': [Offset(l, my), Offset(mx, my)],
      'g2': [Offset(mx, my), Offset(r, my)],
      'i': [Offset(mx, top), Offset(mx, my)],
      'l': [Offset(mx, my), Offset(mx, bot)],
      'h': [Offset(l, top), Offset(mx, my)],
      'j': [Offset(r, top), Offset(mx, my)],
      'k': [Offset(l, bot), Offset(mx, my)],
      'm': [Offset(r, bot), Offset(mx, my)],
    };

    var x = 0.0;
    for (final ch in text.split('')) {
      if (ch == ' ') {
        x += cell * 0.7 * h;
        continue;
      }
      if (ch == ':') {
        final side = SegmentText.colon * h;
        canvas.drawRect(Rect.fromLTWH(x, h * 0.19, side, side), paint);
        canvas.drawRect(Rect.fromLTWH(x, h * 0.62, side, side), paint);
        x += (SegmentText.colon + gap) * h;
        continue;
      }
      for (final name in (_glyphs[ch] ?? '').split(' ')) {
        final line = lines[name];
        if (line == null) continue;
        final diagonal = 'hjkm'.contains(name);
        final a = line[0] + Offset(x, 0), b = line[1] + Offset(x, 0);
        final u = (b - a) / (b - a).distance;
        final n = Offset(-u.dy, u.dx);
        final th = diagonal ? t * 0.75 : t;
        final p = a + u * (diagonal ? t : t * 0.12);
        final q = b - u * (diagonal ? t : t * 0.12);
        canvas.drawPath(
          Path()
            ..addPolygon([
              p,
              p + u * (th / 2) + n * (th / 2),
              q - u * (th / 2) + n * (th / 2),
              q,
              q - u * (th / 2) - n * (th / 2),
              p + u * (th / 2) - n * (th / 2),
            ], true),
          paint,
        );
      }
      x += (cell + gap) * h;
    }
  }

  @override
  bool shouldRepaint(_SegmentPainter old) => old.text != text || old.color != color;
}

/// Angka garis: halus membulat (tema putih) atau kotak (tema jelly).
/// Karakter: 0-9, ':' dan '|'.
class LineDigits extends StatelessWidget {
  const LineDigits(
    this.text, {
    super.key,
    required this.height,
    required this.color,
    required this.stroke,
    this.blocky = false,
  });

  final String text;
  final Color color;
  final double height, stroke;
  final bool blocky;

  double _width(String ch) => (ch == ':' || ch == '|') ? height * 0.12 : height * 0.56;

  @override
  Widget build(BuildContext context) {
    var width = 0.0;
    for (final ch in text.split('')) {
      width += _width(ch) + height * 0.22;
    }
    width -= height * 0.22;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: EdgeInsets.all(stroke / 2),
          child: CustomPaint(size: Size(width, height), painter: _LinePainter(this)),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.d);
  final LineDigits d;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = d.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = d.stroke
      ..strokeCap = d.blocky ? StrokeCap.square : StrokeCap.round
      ..strokeJoin = d.blocky ? StrokeJoin.miter : StrokeJoin.round;
    var x = 0.0;
    for (final ch in d.text.split('')) {
      final w = d._width(ch);
      final path = d.blocky ? _blocky(ch, w, size.height) : _round(ch, w, size.height);
      canvas.drawPath(path.shift(Offset(x, 0)), paint);
      x += w + d.height * 0.22;
    }
  }

  Path _colon(String ch, double w, double h) {
    final p = Path();
    if (ch == '|') {
      p
        ..moveTo(w / 2, h * 0.33)
        ..lineTo(w / 2, h * 0.67);
    } else {
      p
        ..moveTo(w / 2, h * 0.3)
        ..lineTo(w / 2, h * 0.34)
        ..moveTo(w / 2, h * 0.68)
        ..lineTo(w / 2, h * 0.72);
    }
    return p;
  }

  Path _blocky(String ch, double w, double h) {
    if (ch == ':' || ch == '|') return _colon(ch, w, h);
    final p = Path();
    void line(double x1, double y1, double x2, double y2) {
      p
        ..moveTo(x1 * w, y1 * h)
        ..lineTo(x2 * w, y2 * h);
    }

    final on = (_glyphs[ch] ?? '').split(' ');
    if (on.contains('a')) line(0, 0, 1, 0);
    if (on.contains('b')) line(1, 0, 1, .5);
    if (on.contains('c')) line(1, .5, 1, 1);
    if (on.contains('d')) line(0, 1, 1, 1);
    if (on.contains('e')) line(0, .5, 0, 1);
    if (on.contains('f')) line(0, 0, 0, .5);
    if (on.contains('g1')) line(0, .5, 1, .5);
    return p;
  }

  Path _round(String ch, double w, double h) {
    final p = Path();
    void m(double x, double y) => p.moveTo(x * w, y * h);
    void l(double x, double y) => p.lineTo(x * w, y * h);
    void c(double a, double b, double e, double f, double x, double y) =>
        p.cubicTo(a * w, b * h, e * w, f * h, x * w, y * h);

    switch (ch) {
      case '0':
        p.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), Radius.circular(w * .48)));
      case '1':
        m(.2, .2);
        l(.62, 0);
        l(.62, 1);
      case '2':
        m(0, .25);
        c(0, -.08, 1, -.08, 1, .26);
        c(1, .48, .2, .74, 0, 1);
        l(1, 1);
      case '3':
        m(.05, .15);
        c(.3, -.08, 1, -.02, 1, .25);
        c(1, .42, .75, .48, .4, .48);
        c(.8, .48, 1, .58, 1, .74);
        c(1, 1.05, .2, 1.08, 0, .83);
      case '4':
        m(.75, 1);
        l(.75, 0);
        l(0, .7);
        l(1, .7);
      case '5':
        m(.92, 0);
        l(.12, 0);
        l(.06, .46);
        c(.35, .32, 1, .34, 1, .68);
        c(1, 1.06, .2, 1.08, 0, .85);
      case '6':
        m(.85, .06);
        c(.35, -.1, 0, .25, 0, .66);
        c(0, 1.11, 1, 1.11, 1, .68);
        c(1, .32, .2, .3, 0, .62);
      case '7':
        m(0, 0);
        l(1, 0);
        l(.32, 1);
      case '8':
        p.addRRect(RRect.fromRectAndRadius(
            Rect.fromLTRB(w * .05, 0, w * .95, h * .47), Radius.circular(w * .45)));
        p.addRRect(RRect.fromRectAndRadius(
            Rect.fromLTRB(0, h * .47, w, h), Radius.circular(w * .48)));
      case '9':
        m(1, .38);
        c(.8, .7, 0, .68, 0, .32);
        c(0, -.11, 1, -.11, 1, .34);
        c(1, .75, .65, 1.1, .15, .94);
      default:
        return _colon(ch, w, h);
    }
    return p;
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.d.text != d.text || old.d.color != d.color;
}
