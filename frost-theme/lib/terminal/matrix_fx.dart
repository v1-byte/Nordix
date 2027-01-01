import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Latar terminal: hujan kode, garis pemindai, dan bingkai neon berdenyut.
class TerminalFx extends StatefulWidget {
  const TerminalFx({super.key, required this.enabled, required this.rain, required this.glow, required this.child});

  final bool enabled;
  final Color rain;
  final Color glow;
  final Widget child;

  @override
  State<TerminalFx> createState() => _TerminalFxState();
}

class _TerminalFxState extends State<TerminalFx> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _c.repeat();
  }

  @override
  void didUpdateWidget(TerminalFx old) {
    super.didUpdateWidget(old);
    if (widget.enabled == old.enabled) return;
    widget.enabled ? _c.repeat() : _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (widget.enabled)
          IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _RainPainter(_c, widget.rain)))),
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final pulse = widget.enabled ? (math.sin(_c.value * math.pi * 8) + 1) / 2 : .5;
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: widget.glow.withOpacity(widget.enabled ? .35 + .5 * pulse : .22),
                    width: 1,
                  ),
                ),
              );
            },
          ),
        ),
      ]);
}

class _RainPainter extends CustomPainter {
  _RainPainter(this.t, this.color) : super(repaint: t);

  final Animation<double> t;
  final Color color;

  static const _glyphs = '01<>[]{}#\$%&*+=ｱｲｳｴｵｶｷｸ';
  static const _cell = 15.0;
  static const _tail = 9;
  // huruf disiapkan sekali per warna supaya tidak ditata ulang tiap frame
  static final Map<int, TextPainter> _cache = {};

  TextPainter _glyph(int g, int level) =>
      _cache.putIfAbsent(Object.hash(color, g, level), () {
        final a = level == 0 ? .42 : .22 * (1 - level / _tail);
        return TextPainter(
          text: TextSpan(
            text: _glyphs[g],
            style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: color.withOpacity(a)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      });

  @override
  void paint(Canvas canvas, Size size) {
    final rows = (size.height / _cell).ceil() + _tail;
    final step = (t.value * 12 * 12).floor(); // 12 langkah per detik
    for (var col = 0; col * _cell * 1.4 < size.width; col++) {
      final head = (step * (1 + col % 3) ~/ 2 + col * 37) % rows;
      for (var i = 0; i < _tail; i++) {
        final row = head - i;
        if (row < 0 || row * _cell > size.height) continue;
        final g = (col * 7 + row * 13) % _glyphs.length;
        _glyph(g, i).paint(canvas, Offset(col * _cell * 1.4, row * _cell));
      }
    }
    final y = (t.value * 3 % 1) * size.height;
    canvas.drawRect(Rect.fromLTWH(0, y, size.width, 2), Paint()..color = color.withOpacity(.18));
  }

  @override
  bool shouldRepaint(_RainPainter old) => old.color != color;
}
