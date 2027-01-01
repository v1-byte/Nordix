// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'package:flutter/material.dart';

import '../core/palette.dart';
import 'charts.dart' show SegmentPainter;

const kEase = Cubic(0.22, 1, 0.36, 1);

/// Area sentuh minimum tombol ikon.
const double kTapWidth = 40;
const double kTapHeight = 44;

class PanelBox extends StatelessWidget {
  final Widget child;
  final Color? borderColor;
  final List<BoxShadow>? shadow;
  const PanelBox({super.key, required this.child, this.borderColor, this.shadow});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: P.panel,
          border: Border.all(color: borderColor ?? P.line),
          borderRadius: BorderRadius.circular(6),
          boxShadow: shadow,
        ),
        child: CustomPaint(
          foregroundPainter: _CornerPainter(borderColor ?? P.cyan),
          child: child,
        ),
      );
}

/// Siku HUD dan garis cahaya di tepi panel.
class _CornerPainter extends CustomPainter {
  final Color color;
  _CornerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..strokeWidth = 2
      ..color = color;
    for (final (x, y) in [(0.0, 0.0), (w, 0.0), (0.0, h), (w, h)]) {
      canvas.drawLine(Offset(x, y), Offset(x == 0 ? 12 : w - 12, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y == 0 ? 12 : h - 12), p);
    }
    canvas.drawRect(
        Rect.fromLTWH(0, 0, w, 1.5),
        Paint()
          ..shader = LinearGradient(
                  colors: [color.withOpacity(0), color.withOpacity(.8), color.withOpacity(0)])
              .createShader(Rect.fromLTWH(0, 0, w, 1.5)));
  }

  @override
  bool shouldRepaint(_CornerPainter o) => o.color != color;
}

/// Buka/tutup bagian dengan animasi, anak tetap hidup (state terminal tidak hilang).
class Fold extends StatelessWidget {
  final bool open;
  final Widget child;
  const Fold({super.key, required this.open, required this.child});

  @override
  Widget build(BuildContext context) {
    final v = open ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: v, end: v),
      duration: const Duration(milliseconds: 450),
      curve: kEase,
      child: ExcludeFocus(
        excluding: !open,
        child: IgnorePointer(ignoring: !open, child: child),
      ),
      builder: (context, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: t,
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final IconData icon;
  final double size;
  const IconBtn(
      {super.key,
      required this.label,
      required this.onTap,
      required this.icon,
      this.size = 13});

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        button: true,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // Area sentuh 40x44 (pedoman 44-48 px), tampilan visual tetap ringkas 28 px.
          child: SizedBox(
            width: kTapWidth,
            height: kTapHeight,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: P.panel2,
                  border: Border.all(color: P.line30),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Icon(icon, size: size + 2, color: P.tone(const Color(0xFF9DB4C8))),
              ),
            ),
          ),
        ),
      );
}

/// Tombol nav (Wilayah/Grafik/Terminal) & chip kolom.
class ToggleChip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  final bool big;

  /// true: chip melebar mengisi ruang induknya (mis. di dalam [Expanded]).
  final bool fill;
  const ToggleChip(
      {super.key,
      required this.label,
      required this.on,
      required this.onTap,
      this.big = true,
      this.fill = false});

  @override
  Widget build(BuildContext context) {
    final deco = on
        ? BoxDecoration(
            gradient: big
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [P.tone(const Color(0xFFFFB03A)), P.orange])
                : null,
            color: big ? null : P.orange,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
                color: big ? P.tone(const Color(0xE6FFCD8C)) : P.tone(const Color(0xCCFFCD8C))),
            boxShadow: big
                ? [BoxShadow(color: P.orange.withOpacity(.35), blurRadius: 10)]
                : null,
          )
        : BoxDecoration(
            color: P.panel2,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: P.line25),
          );
    final text = Text(
      label,
      maxLines: 1,
      softWrap: false,
      style: tx(big ? 10.5 : 9,
          color: on ? P.tone(const Color(0xFF2A1500)) : P.mute,
          w: FontWeight.w800,
          ls: big ? 0.6 : 0.5),
    );
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // Area sentuh minimal 44 px (utama) / 40 px (chip kolom); chip visual
        // tetap ringkas di tengahnya.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: big ? 44 : 40),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: fill
                  ? const EdgeInsets.symmetric(horizontal: 4, vertical: 8)
                  : big
                      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                      : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: deco,
              child: fill
                  // label mengecil bila ruang sempit, tidak pernah terpotong
                  ? SizedBox(
                      width: double.infinity,
                      child: FittedBox(fit: BoxFit.scaleDown, child: text),
                    )
                  : text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu kolom di grid 3 kolom.
class ColumnCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onClose;
  final Widget child;
  const ColumnCard(
      {super.key,
      required this.title,
      required this.icon,
      required this.onClose,
      required this.child});

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 186),
        padding: const EdgeInsets.fromLTRB(10, 2, 2, 10),
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: P.line18),
            bottom: BorderSide(color: P.line18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 16, color: P.orange),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: cond(15, w: FontWeight.w600, ls: 1.3)),
                ),
              ),
              Semantics(
                label: 'Tutup kolom ${title.toLowerCase()}',
                button: true,
                excludeSemantics: true,
                onTap: onClose,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          border: Border.all(color: P.line25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(Icons.close, size: 15, color: P.dim),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );
}

/// Bar horizontal berlabel (ANCAMAN / SUMBER).
class BarMeter extends StatelessWidget {
  final String name;
  final double val;
  final Color color;
  const BarMeter(
      {super.key, required this.name, required this.val, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
                child: Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tx(9.5))),
            const SizedBox(width: 6),
            Text('${val.round()}%',
                style: tx(9.5, color: color, w: FontWeight.w700)),
          ]),
          const SizedBox(height: 3),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: P.tone(const Color(0x335A8CB9)),
              borderRadius: BorderRadius.circular(99),
            ),
            clipBehavior: Clip.hardEdge,
            alignment: Alignment.centerLeft,
            child: CustomPaint(
              foregroundPainter: SegmentPainter(),
              child: TweenAnimationBuilder<double>(
              tween: Tween(begin: val, end: val),
              duration: const Duration(milliseconds: 750),
              curve: kEase,
              builder: (_, v, __) => FractionallySizedBox(
                widthFactor: (v / 100).clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    gradient: LinearGradient(
                        colors: [color.withOpacity(.6), color]),
                    boxShadow: [BoxShadow(color: color, blurRadius: 7)],
                  ),
                ),
              ),
            ),
            ),
          ),
        ]),
      );
}

class StatRow extends StatelessWidget {
  final String label, val;
  final Color color;
  const StatRow(
      {super.key, required this.label, required this.val, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
                child: Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tx(9, color: P.dim))),
            const SizedBox(width: 6),
            Text(val, style: tx(10.5, color: color, w: FontWeight.w700)),
          ],
        ),
      );
}

class LegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final double val;
  const LegendRow(
      {super.key, required this.color, required this.label, required this.val});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Expanded(
              child: Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tx(9, color: P.soft))),
          Text('${val.round()}%',
              style: tx(9, color: Colors.white, w: FontWeight.w700)),
        ]),
      );
}

/// Titik berdenyut pada tombol LIVE.
class PingDot extends StatefulWidget {
  final Color color;
  final bool ping;
  const PingDot({super.key, required this.color, required this.ping});
  @override
  State<PingDot> createState() => _PingDotState();
}

class _PingDotState extends State<PingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 6,
        height: 6,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          if (widget.ping)
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final t = (_c.value / 0.8).clamp(0.0, 1.0);
                return Opacity(
                  opacity: .8 * (1 - t),
                  child: Transform.scale(
                    scale: 1 + 1.6 * t,
                    child: Container(
                        decoration: BoxDecoration(
                            color: widget.color, shape: BoxShape.circle)),
                  ),
                );
              },
            ),
          Container(
              decoration:
                  BoxDecoration(color: widget.color, shape: BoxShape.circle)),
        ]),
      );
}
