import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/palette.dart';
import '../core/terminal_engine.dart';

final _token = RegExp(
    r'''(?<url>https?://\S+|(?:/[\w.\-]+){2,})|(?<str>"[^"]*"|'[^']*')|(?<ip>\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b)|(?<port>\b\d+/(?:tcp|udp)\b)|(?<bad>\b(?:ERR|ERROR|GAGAL|gagal|tertutup|closed|BLOKIR|denied)\b)|(?<good>\b(?:OK|AMAN|aman|aktif|terbuka|open|online|sukses|selesai)\b)|(?<warn>\b(?:WASPADA|waspada|WARN|peringatan)\b)|(?<flag>(?<![\w])--?[a-zA-Z][\w\-]*)|(?<num>\b\d+(?:[.,]\d+)?(?:%|×|ms|s|KB|MB|GB)?(?![\w]))''');

const _purple = Color(0xFFC792EA), _yellow = Color(0xFFFFD866), _pink = Color(0xFFFF7AB2);

Color? _colorOf(RegExpMatch m) {
  if (m.namedGroup('url') != null) return const Color(0xFF7FB4FF);
  if (m.namedGroup('str') != null) return const Color(0xFFC3E88D);
  if (m.namedGroup('ip') != null) return _pink;
  if (m.namedGroup('port') != null) return _purple;
  if (m.namedGroup('bad') != null) return P.red;
  if (m.namedGroup('good') != null) return P.green;
  if (m.namedGroup('warn') != null) return P.warn;
  if (m.namedGroup('flag') != null) return _purple;
  return _yellow;
}

/// Mewarnai teks biasa; segmen yang sudah punya warna khusus dibiarkan.
List<Seg> highlight(List<Seg> segs) {
  final out = <Seg>[];
  for (final s in segs) {
    if (s.c != P.ink) {
      out.add(s);
      continue;
    }
    var last = 0;
    for (final m in _token.allMatches(s.t)) {
      if (m.start > last) out.add(Seg(s.t.substring(last, m.start), s.c));
      out.add(Seg(m[0]!, _colorOf(m)!));
      last = m.end;
    }
    if (last < s.t.length) out.add(Seg(s.t.substring(last), s.c));
  }
  return out;
}

/// Kolom input: nama perintah hijau/merah, opsi ungu, angka kuning.
class CommandController extends TextEditingController {
  final Set<String> known;
  CommandController(this.known);

  @override
  TextSpan buildTextSpan(
      {required BuildContext context, TextStyle? style, required bool withComposing}) {
    var first = true;
    return TextSpan(style: style, children: [
      for (final m in RegExp(r'\s+|\S+').allMatches(text))
        () {
          final w = m[0]!;
          if (w.trim().isEmpty) return TextSpan(text: w);
          final Color c;
          if (first) {
            c = known.contains(w) ? P.green : P.red;
            first = false;
          } else if (w.startsWith('-')) {
            c = _purple;
          } else if (double.tryParse(w) != null) {
            c = _yellow;
          } else {
            c = P.cyan;
          }
          return TextSpan(text: w, style: TextStyle(color: c));
        }()
    ]);
  }
}

/// Baris yang "diketik". Sisa teks dibuat transparan agar tata letak tetap stabil.
class TypedLine extends StatelessWidget {
  final List<Seg> segs;
  final TextStyle Function(Color) style;
  final bool animate;
  final VoidCallback onDone;
  const TypedLine(
      {super.key,
      required this.segs,
      required this.style,
      required this.animate,
      required this.onDone});

  @override
  Widget build(BuildContext context) {
    final len = segs.fold<int>(0, (a, s) => a + s.t.length);
    final on = animate && !MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: on ? 0 : 1, end: 1),
      duration: Duration(milliseconds: on ? min(len * 14, 900) : 0),
      onEnd: onDone,
      builder: (_, v, __) {
        var left = (len * v).floor();
        final spans = <TextSpan>[];
        for (final s in segs) {
          final n = min(left, s.t.length);
          left -= n;
          if (n > 0) {
            spans.add(TextSpan(
                text: s.t.substring(0, n),
                style: style(s.c).copyWith(
                    shadows: [Shadow(color: s.c.withOpacity(.55), blurRadius: 6)])));
          }
          if (n < s.t.length) {
            spans.add(TextSpan(text: s.t.substring(n), style: style(Colors.transparent)));
          }
        }
        return Text.rich(TextSpan(children: spans));
      },
    );
  }
}

/// Bilah judul terminal dengan indikator proses berputar.
class TerminalBar extends StatefulWidget {
  final bool busy;
  const TerminalBar({super.key, required this.busy});
  @override
  State<TerminalBar> createState() => _TerminalBarState();
}

class _TerminalBarState extends State<TerminalBar> {
  Timer? _timer;
  int _i = 0;

  void _sync() {
    if (widget.busy) {
      _timer ??= Timer.periodic(
          const Duration(milliseconds: 90), (_) => setState(() => _i++));
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(TerminalBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.busy ? P.orange : P.green;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        for (final c in [P.red, P.warn, P.green])
          Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Expanded(
            child: Text('root@aegis',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(10, color: P.dim))),
        Text(widget.busy ? '${'|/-\\'[_i % 4]} memproses' : '● siap',
            style: mono(10, color: col, w: FontWeight.w700)),
      ]),
    );
  }
}

/// Garis pindai tipis ala monitor CRT.
class ScanlinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x14FFFFFF);
    for (var y = 0.0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, .6), p);
    }
  }

  @override
  bool shouldRepaint(ScanlinePainter old) => false;
}

/// Jendela proses di dalam terminal. Judulnya tetap; tarik titik di sudut kanan atas
/// untuk mengubah tinggi, ketuk titik untuk mengecilkan atau membuka.
class ProcessPanel extends StatefulWidget {
  final List<List<Seg>> lines;
  final bool busy;
  final double maxBody;
  const ProcessPanel(
      {super.key, required this.lines, required this.busy, required this.maxBody});
  @override
  State<ProcessPanel> createState() => _ProcessPanelState();
}

class _ProcessPanelState extends State<ProcessPanel> {
  double _h = 90;
  bool _open = true;

  @override
  void didUpdateWidget(ProcessPanel old) {
    super.didUpdateWidget(old);
    if (widget.busy && !old.busy) _open = true;
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.busy ? P.orange : P.cyan;
    final maxH = max(widget.maxBody, 0.0);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.55),
        border: Border.all(color: col.withOpacity(.6)),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          height: 28,
          padding: const EdgeInsets.only(left: 8),
          color: col.withOpacity(.12),
          child: Row(children: [
            Expanded(
                child: Text('PROSES  ${widget.lines.length} baris',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(10, color: col, w: FontWeight.w700))),
            Semantics(
              button: true,
              label: _open ? 'Kecilkan panel proses' : 'Buka panel proses',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _open = !_open),
                onVerticalDragUpdate: (d) => setState(() {
                  _open = true;
                  _h = (min(_h, maxH) - d.delta.dy).clamp(0.0, maxH);
                }),
                child: SizedBox(
                  width: 40,
                  child: Center(
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: col, blurRadius: 8)]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
        if (widget.busy) LinearProgressIndicator(minHeight: 2, color: col),
        AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: _open ? min(_h, maxH) : 0,
          width: double.infinity,
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: widget.lines.length,
            itemBuilder: (_, i) => Text.rich(TextSpan(children: [
              for (final s in highlight(widget.lines[widget.lines.length - 1 - i]))
                TextSpan(text: s.t, style: mono(11.5, color: s.c, h: 1.45)),
            ])),
          ),
        ),
      ]),
    );
  }
}
