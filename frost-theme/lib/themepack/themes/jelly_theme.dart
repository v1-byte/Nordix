import 'dart:math';

import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/state.dart';
import '../widgets/common.dart';
import '../widgets/digits.dart';
import '../widgets/painters.dart';

const _blue = Color(0xFF5B90D8);
const _ink = Color(0xFF26262B);
const _pinkTint = Color(0xFFF6A9C4);
const _blueTint = Color(0xFFA5C2F4);
const _greenTint = Color(0xFF9BE8C6);
const _peachTint = Color(0xFFFFC3A8);
const _purpleTint = Color(0xFFBFB2F4);

const _greetings = [
  'Semangat hari ini! 🐾',
  'Jangan lupa minum air 💧',
  'Istirahat sebentar juga boleh ☁️',
  'Kamu sudah hebat ✨',
];

/// Tema 3: jelly pastel (kanvas 1152 x 2048).
class JellyTheme extends StatelessWidget {
  const JellyTheme({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD6F0FB), Color(0xFFF5E4F1), Color(0xFFE9F1FC)],
        ),
      ),
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => Stage(
          width: 1152,
          top: 60,
          bottom: 1920,
          boxes: [
            Box(0, 0, 1152, 1920, RepaintBoundary(child: CustomPaint(painter: Draw(_background)))),
            _time(),
            _electricity(context),
            _youtube(context),
            _restOfDay(),
            _cat(context),
            _water(),
            ..._shortcuts(context),
            ..._year(context),
            _analog(),
            _camera(context),
            const Box(470, 1862, 700, 1912, _Dots()),
            hot(440, 1840, 730, 1920, () => pickTheme(context)),
          ],
        ),
      ),
    );
  }

  Box _time() => group(100, 135, 660, 420, [
        Box(170, 164, 516, 268, Live((now) => LineDigits(
              '${two(hour12(now))}:${two(now.minute)}',
              height: 94,
              stroke: 14,
              blocky: true,
              color: _blue,
            ))),
        Box(516, 196, 636, 266, Live((now) => LineDigits(
              ':${two(now.second)}',
              height: 56,
              stroke: 10,
              blocky: true,
              color: _blue,
            ))),
        Box(174, 280, 520, 334,
            Live((now) => Label(dayLong[now.weekday - 1], size: 44, color: _blue, align: Alignment.centerLeft))),
        Box(174, 342, 420, 392, Live((now) => Label('${two(now.month)}-${two(now.day)}',
            size: 38, color: _blue, align: Alignment.centerLeft))),
      ], onTap: () => Native.open('clock'));

  Box _electricity(BuildContext context) {
    const bars = [
      (Rect.fromLTRB(890, 148, 990, 186), Color(0xFF9B8BE0)),
      (Rect.fromLTRB(885, 196, 993, 227), Color(0xFF90BCEC)),
      (Rect.fromLTRB(892, 236, 992, 266), Color(0xFF92E8BC)),
      (Rect.fromLTRB(905, 278, 983, 307), Color(0xFFFFB396)),
      (Rect.fromLTRB(917, 319, 981, 349), Color(0xFFF9A3BC)),
    ];
    return group(820, 120, 1062, 480, [
      const Box(890, 134, 1002, 360, DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0x99FFFFFF),
          borderRadius: BorderRadius.all(Radius.circular(56)),
          boxShadow: [BoxShadow(color: Color(0x22B06A50), offset: Offset(-3, 4), blurRadius: 12)],
        ),
      )),
      for (var i = 0; i < bars.length; i++)
        Box(bars[i].$1.left, bars[i].$1.top, bars[i].$1.right, bars[i].$1.bottom,
            ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => DecoratedBox(
            decoration: BoxDecoration(
              color: b.level > (4 - i) * 20 ? bars[i].$2 : bars[i].$2.withOpacity(.22),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(i == 0 ? 40 : 15),
                bottom: Radius.circular(i == 4 ? 22 : 15),
              ),
            ),
          ),
        )),
      const Box(875, 378, 1040, 416, Label('electricity', size: 30, color: _ink)),
      const Box(903, 420, 1010, 466, DecoratedBox(
        decoration: BoxDecoration(color: _peachTint, borderRadius: BorderRadius.all(Radius.circular(23))),
      )),
      Box(906, 422, 1007, 464, ValueListenableBuilder<BatteryInfo>(
        valueListenable: battery,
        builder: (_, b, __) => Label('${b.level}%', size: 31, color: Colors.white),
      )),
    ], onTap: () => Native.open('battery'));
  }

  Box _youtube(BuildContext context) => appGroup(context, 'youtube', 440, 440, 775, 610, [
        const Box(482, 486, 645, 524, Label('YouTube', size: 30, color: _ink, spacing: 1.5)),
        const Box(460, 537, 652, 590, DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0x88FFFFFF),
            borderRadius: BorderRadius.all(Radius.circular(27)),
            boxShadow: [BoxShadow(color: Color(0x225FB08A), offset: Offset(0, 4), blurRadius: 8)],
          ),
        )),
        Box(474, 545, 638, 582, CustomPaint(painter: Draw(_miniBars))),
        const Box(662, 455, 762, 552, DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFFF6A8C0),
            borderRadius: BorderRadius.all(Radius.circular(20)),
            boxShadow: [BoxShadow(color: Color(0x33000000), offset: Offset(3, 5), blurRadius: 8)],
          ),
        )),
        // Tidak const supaya ikon ikut berubah saat pintasan diganti.
        Box(672, 465, 752, 542,
            AppIcon('youtube', fallback: const Icon(Icons.play_circle_fill, color: Colors.white))),
      ]);

  Box _restOfDay() {
    Box pill(double top, String Function(int) read) => Box(124, top, 212, top + 48, DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0x99FFFFFF),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0x33D0708E)),
          ),
          child: Live((now) => Label(read(1440 - now.hour * 60 - now.minute), size: 32, color: _ink)),
        ));
    return group(88, 570, 290, 870, [
      const Box(92, 612, 240, 644, Label('The rest of the today', size: 18, color: _ink)),
      pill(655, (m) => two(m ~/ 60)),
      const Box(148, 708, 188, 748, Label('h', size: 28, color: _ink)),
      pill(753, (m) => two(m % 60)),
      const Box(148, 808, 188, 848, Label('m', size: 28, color: _ink)),
      Box(234, 594, 266, 856, Live((now) => CustomPaint(painter: Draw((c, s) {
            c.drawRRect(
              RRect.fromLTRBR(3, 0, s.width - 3, s.height, const Radius.circular(14)),
              Paint()
                ..shader = verticalShader(
                    Offset.zero & s, const Color(0xFFD9B8E4), const Color(0xFFFAE6B8)),
            );
            final knob = Offset(s.width / 2, 16 + (s.height - 32) * dayFraction(now));
            c.drawCircle(knob + const Offset(0, 3), 15,
                Paint()
                  ..color = const Color(0x33000000)
                  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
            c.drawCircle(knob, 15, Paint()..color = Colors.white);
          }, key: now.minute)))),
    ], onTap: () => Native.open('calendar'));
  }

  Box _cat(BuildContext context) => group(785, 550, 1080, 785, [
        Box(785, 550, 1080, 785, CustomPaint(painter: Draw(_kitty))),
      ], onTap: () => Native.open('torch'));

  Box _water() {
    void change(int delta) =>
        settings.update(() => settings.water = (settings.water + delta).clamp(0, 8));
    Box button(double cy, IconData icon, int delta) => group(640, cy - 28, 696, cy + 28, [
          Box(644, cy - 24, 692, cy + 24, DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF6E9FE4),
              boxShadow: [BoxShadow(color: Color(0x33000000), offset: Offset(0, 4), blurRadius: 6)],
            ),
            child: Icon(icon, color: Colors.white, size: 36),
          )),
        ], onTap: () => change(delta));
    return group(340, 668, 730, 890, [
      Box(362, 716, 486, 850, CustomPaint(painter: Draw((c, s) => _cup(c, s, settings.water / 8), key: settings.water))),
      const Box(485, 752, 642, 780, Label('Drink water records', size: 18, color: _ink)),
      const Box(505, 795, 588, 839, DecoratedBox(
        decoration: BoxDecoration(color: Color(0xFF7BA9E8), borderRadius: BorderRadius.all(Radius.circular(22))),
      )),
      Box(507, 796, 586, 838, Label('${settings.water}/8', size: 30, color: Colors.white)),
      const Box(590, 797, 642, 839, Label('cup', size: 31, color: _ink)),
      button(742, Icons.add, 1),
      button(825, Icons.remove, -1),
    ]);
  }

  List<Box> _shortcuts(BuildContext context) {
    Widget disc(Color a, Color b) => DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]),
          ),
        );
    return [
      group(95, 945, 300, 1140, [
        Box(124, 973, 268, 1117, disc(const Color(0xFFB9EBD6), const Color(0xFFF2D9EC))),
        Box(150, 996, 243, 1096, CustomPaint(
            painter: Draw((c, s) => drawPerson(c, s, const Color(0xFF6E9BEA), const Color(0xFFC3BDF0))))),
      ], onTap: () => openProfile(context)),
      appGroup(context, 'terminal', 380, 950, 585, 1150, [
        Box(414, 974, 554, 1114, disc(const Color(0xFFFDF4E4), const Color(0xFFFBEBDD))),
        const Box(434, 993, 536, 1102, dragonImage),
      ]),
    ];
  }

  List<Box> _year(BuildContext context) {
    Box pill(double l, double t, double r, double b) => Box(l, t, r, b, const DecoratedBox(
          decoration: BoxDecoration(color: Color(0xE6FFFFFF), borderRadius: BorderRadius.all(Radius.circular(22))),
        ));
    Widget cell(String slot, String name, Color color, IconData icon, bool textFirst) {
      final text = Expanded(flex: 3, child: Label(name, size: 22, color: color));
      final image = Expanded(
        flex: 2,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: AppIcon(slot, fallback: Icon(icon, color: color)),
        ),
      );
      return Shortcut(slot,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: textFirst ? [text, image] : [image, text]),
          ));
    }

    return [
      group(700, 875, 1110, 1066, [
        Box(866, 878, 1050, 1062, Live((now) => CustomPaint(painter: Draw((c, s) {
              final center = s.center(Offset.zero);
              final total = daysInYear(now.year);
              final rest = (total - dayOfYear(now)) / total;
              c.drawCircle(center, 90, Paint()..color = const Color(0xF2FFFFFF));
              c.drawCircle(center, 64, Paint()..color = const Color(0x40F6A9C4));
              final ring = Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 13
                ..strokeCap = StrokeCap.round
                ..color = const Color(0xFFDDE3F8);
              c.drawCircle(center, 77, ring);
              ring.color = const Color(0xFFF69DB8);
              c.drawArc(Rect.fromCircle(center: center, radius: 77), -pi / 2, -2 * pi * rest, false, ring);
            }, key: now.day)))),
        Box(912, 946, 1004, 996,
            Live((now) => Label('${daysInYear(now.year) - dayOfYear(now)}', size: 46, color: _ink))),
        pill(694, 1020, 886, 1064),
        const Box(700, 1022, 880, 1062, Label('The rest of the year', size: 21, color: _ink)),
        pill(1042, 1020, 1104, 1062),
        const Box(1045, 1022, 1101, 1060, Label('days', size: 24, color: _ink)),
      ], onTap: () => Native.open('calendar')),
      const Box(738, 1098, 1088, 1282, DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0x66FFFFFF),
          borderRadius: BorderRadius.all(Radius.circular(32)),
          boxShadow: [BoxShadow(color: Color(0x2AC0607C), offset: Offset(0, 6), blurRadius: 14)],
        ),
      )),
      const Box(912, 1100, 914, 1280, ColoredBox(color: Color(0x33B06A88))),
      const Box(740, 1189, 1086, 1191, ColoredBox(color: Color(0x33B06A88))),
      Box(738, 1098, 913, 1190, cell('twitter', 'Twitter', const Color(0xFF4C9BD8), Icons.tag, true)),
      Box(913, 1098, 1088, 1190, cell('facebook', 'Facebook', const Color(0xFF3F73B8), Icons.people, false)),
      Box(738, 1190, 913, 1282, cell('line', 'LINE', const Color(0xFF2EAA7A), Icons.chat_bubble, true)),
      Box(913, 1190, 1088, 1282, cell('whatsapp', 'WhatsApp', const Color(0xFF2EAA7A), Icons.phone, false)),
    ];
  }

  Box _analog() => group(95, 1215, 570, 1615, [
        Box(143, 1246, 483, 1586, Live((now) => CustomPaint(painter: Draw((c, s) {
              final center = s.center(Offset.zero);
              final dot = Paint()
                ..color = _blue
                ..strokeWidth = 5
                ..strokeCap = StrokeCap.round;
              for (var i = 0; i < 60; i++) {
                if (i % 15 == 0) {
                  c.drawLine(polar(center, 136, i / 60), polar(center, 164, i / 60), dot);
                } else if (i % 5 == 0) {
                  c.drawLine(polar(center, 152, i / 60), polar(center, 164, i / 60), dot);
                } else if (i % 2 == 0) {
                  c.drawCircle(polar(center, 163, i / 60), 2.5, dot);
                }
              }
              c.drawCircle(center + const Offset(0, 8), 98,
                  Paint()
                    ..color = const Color(0x335C7FC0)
                    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
              c.drawCircle(center, 98, Paint()..color = const Color(0xFFE6EEFD));
              c.drawCircle(center, 66, Paint()..color = const Color(0xFFF6F8FF));
              hand(c, center, secondTurn(now), 118, 4, Colors.white, tail: 34);
              hand(c, center, hourTurn(now), 62, 9, _blue);
              hand(c, center, minuteTurn(now), 100, 6, _blue);
              c.drawCircle(center, 7, Paint()..color = _ink);
            }, key: now)))),
        const Box(452, 1238, 558, 1290, DecoratedBox(
          decoration: BoxDecoration(color: Color(0xFF6E9FE4), borderRadius: BorderRadius.all(Radius.circular(26))),
        )),
        Box(455, 1240, 555, 1288,
            Live((now) => Label(now.hour < 12 ? 'AM' : 'PM', size: 36, color: Colors.white, spacing: 2))),
      ], onTap: () => Native.open('clock'));

  Box _camera(BuildContext context) => appGroup(context, 'camera', 595, 1400, 1070, 1615, [
        Box(668, 1433, 820, 1585, CustomPaint(painter: Draw(_ringLens))),
        Box(866, 1478, 1002, 1512, CustomPaint(painter: Draw(_ruler))),
        const Box(855, 1508, 1012, 1542, Label('CAMERA', size: 24, color: _ink, spacing: 6)),
        const Box(974, 1556, 989, 1571,
            DecoratedBox(decoration: BoxDecoration(color: Color(0xFF8FD9B8), shape: BoxShape.circle))),
        const Box(995, 1556, 1010, 1571,
            DecoratedBox(decoration: BoxDecoration(color: Color(0xFFF7A58A), shape: BoxShape.circle))),
      ]);
}

/// Indikator halaman: hati untuk halaman ini, titik untuk dua tema lain.
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) {
    const dot = Icon(Icons.circle, size: 24, color: Colors.white);
    return const Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [dot, dot, Icon(Icons.favorite, size: 36, color: Color(0xFFF28FB0))],
    );
  }
}

// ───────────────────────── Bentuk jelly ─────────────────────────

/// Kurva halus tertutup melalui semua titik (x, y, x, y, ...).
Path _smooth(List<double> xy) {
  final p = [for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1])];
  final n = p.length;
  final path = Path()..moveTo(p[0].dx, p[0].dy);
  for (var i = 0; i < n; i++) {
    final p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n];
    final c1 = p1 + (p2 - p0) / 6;
    final c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path..close();
}

void _jelly(Canvas canvas, Path path, Color tint, Offset shine) {
  final rect = path.getBounds();
  canvas.drawPath(
    path.shift(const Offset(3, 16)),
    Paint()
      ..color = const Color(0x3A7088B4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
  );
  canvas.drawPath(
    path,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [tint, Color.lerp(tint, Colors.white, .72)!, Color.lerp(tint, Colors.white, .9)!],
        stops: const [0, .5, 1],
      ).createShader(rect),
  );
  canvas.save();
  canvas.clipPath(path);
  // Bayangan dalam di bawah dan pinggiran mengkilap.
  canvas.drawPath(
    path.shift(const Offset(-6, -18)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = tint.withOpacity(.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..color = const Color(0xD9FFFFFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
  );
  canvas.restore();
  // Kilau.
  final white = Paint()..color = Colors.white;
  canvas.save();
  canvas.translate(shine.dx, shine.dy);
  canvas.rotate(-.65);
  canvas.drawRRect(RRect.fromLTRBR(-4, -13, 30, 9, const Radius.circular(10)), white);
  canvas.drawOval(const Rect.fromLTWH(-24, -5, 13, 28), white);
  canvas.restore();
}

void _background(Canvas canvas, Size size) {
  // Waktu
  _jelly(
      canvas,
      _smooth([
        100, 190, 180, 118, 350, 108, 540, 118, 690, 160, 718, 240, 680, 320, 565, 348,
        450, 370, 390, 440, 300, 495, 190, 492, 108, 430, 88, 310,
      ]),
      _blueTint,
      const Offset(146, 172));
  // Baterai
  _jelly(
      canvas,
      _smooth([
        803, 180, 850, 112, 945, 100, 1035, 135, 1060, 225, 1048, 345, 1062, 430, 1030, 485,
        945, 494, 875, 465, 858, 385, 848, 305, 808, 250,
      ]),
      _peachTint,
      const Offset(846, 158));
  // YouTube
  _jelly(
      canvas,
      _smooth([
        410, 545, 438, 468, 520, 430, 620, 405, 695, 362, 770, 376, 794, 440,
        780, 525, 735, 595, 625, 622, 505, 620, 428, 600,
      ]),
      _greenTint,
      const Offset(462, 500));
  // Sisa hari
  _jelly(
      canvas,
      _smooth([
        86, 615, 120, 555, 200, 538, 272, 558, 300, 625, 282, 705, 292, 800, 270, 868,
        200, 890, 122, 872, 86, 790, 82, 695,
      ]),
      _pinkTint,
      const Offset(152, 572));
  // Air minum
  _jelly(
      canvas,
      _smooth([
        332, 730, 372, 678, 450, 664, 540, 694, 650, 684, 718, 705, 738, 765,
        718, 845, 650, 884, 550, 888, 450, 870, 362, 855, 328, 800,
      ]),
      _blueTint,
      const Offset(360, 710));
  // Profil
  _jelly(
      canvas,
      _smooth([
        86, 1010, 122, 948, 210, 934, 285, 965, 308, 1045, 290, 1118, 220, 1145,
        128, 1136, 88, 1085,
      ]),
      _greenTint,
      const Offset(128, 978));
  // Terminal
  if (sudahLogin.value) _jelly(
      canvas,
      _smooth([
        376, 1015, 408, 955, 495, 946, 570, 972, 590, 1050, 575, 1125, 515, 1152,
        420, 1148, 374, 1100,
      ]),
      _peachTint,
      const Offset(414, 988));
  // Sisa tahun
  _jelly(
      canvas,
      _smooth([
        655, 1140, 690, 995, 778, 895, 900, 840, 1040, 822, 1135, 828, 1140, 1050,
        1134, 1275, 1070, 1328, 955, 1355, 825, 1332, 718, 1270, 665, 1200,
      ]),
      _pinkTint,
      const Offset(798, 948));
  // Jam analog
  _jelly(
      canvas,
      _smooth([
        82, 1285, 135, 1208, 250, 1198, 380, 1215, 500, 1204, 572, 1250, 572, 1345,
        525, 1465, 500, 1590, 420, 1625, 260, 1612, 140, 1622, 84, 1555, 78, 1420,
      ]),
      _blueTint,
      const Offset(140, 1246));
  // Kamera
  final camera = _smooth([
    584, 1450, 625, 1378, 710, 1366, 805, 1420, 910, 1438, 1025, 1446, 1072, 1515,
    1052, 1595, 965, 1628, 855, 1610, 755, 1628, 655, 1602, 595, 1545,
  ]);
  _jelly(canvas, camera, _purpleTint, const Offset(640, 1412));
  canvas.save();
  canvas.clipPath(camera);
  const stripes = [Color(0x88A9C8F0), Color(0x88BFE8D8), Color(0x88F8CDBE)];
  for (var i = 0; i < 3; i++) {
    canvas.drawRect(Rect.fromLTWH(710 + i * 23.0, 1360, 22, 280), Paint()..color = stripes[i]);
  }
  canvas.restore();
}

/// Kucing lucu sederhana.
void _kitty(Canvas canvas, Size s) {
  final head = _smooth([
    22, 165, 22, 80, 30, 14, 82, 38, 148, 28, 215, 38, 268, 12, 273, 75, 278, 160,
    245, 205, 150, 212, 55, 205,
  ]);
  _jelly(canvas, head, _purpleTint, const Offset(58, 62));
  canvas.drawOval(const Rect.fromLTRB(40, 52, 258, 196), Paint()..color = const Color(0xCCFFFFFF));
  final eye = Paint()..color = const Color(0xFF4A3E66);
  for (final x in [96.0, 200.0]) {
    canvas.drawCircle(Offset(x, 114), 16, eye);
    canvas.drawCircle(Offset(x - 5, 108), 5.5, Paint()..color = Colors.white);
  }
  final blush = Paint()
    ..color = const Color(0x77F59AB4)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  canvas.drawOval(const Rect.fromLTWH(48, 132, 40, 24), blush);
  canvas.drawOval(const Rect.fromLTWH(208, 132, 40, 24), blush);
  final mouth = Paint()
    ..color = const Color(0xFF4A3E66)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;
  canvas.drawArc(const Rect.fromLTWH(128, 126, 20, 18), 0, pi, false, mouth);
  canvas.drawArc(const Rect.fromLTWH(148, 126, 20, 18), 0, pi, false, mouth);
  for (final x in [36.0, 260.0]) {
    canvas.drawCircle(Offset(x, 200), 34,
        Paint()
          ..color = const Color(0x337060B0)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawCircle(Offset(x, 194), 34, Paint()..color = const Color(0xFFECE9FD));
    canvas.drawCircle(Offset(x - 10, 183), 8, Paint()..color = Colors.white);
  }
}

void _miniBars(Canvas canvas, Size s) {
  const h = <double>[14, 22, 26, 16, 24, 8, 26, 14, 30, 18, 24, 26, 20, 14, 28, 6, 18, 22];
  final paint = Paint()
    ..color = _blue
    ..strokeWidth = 3.5;
  for (var i = 0; i < h.length; i++) {
    final x = 4 + i * 9.0;
    canvas.drawLine(Offset(x, s.height - 3 - h[i]), Offset(x, s.height - 3), paint);
  }
}

void _cup(Canvas canvas, Size s, double fill) {
  final line = Paint()
    ..color = const Color(0xFF6496DC)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  // Air: tinggi mengikuti jumlah gelas.
  if (fill > 0) {
    final level = 114 - 66 * fill.clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromLTRBR(36, level, 108, 114, const Radius.circular(5)),
        Paint()..color = const Color(0xFF7BA9E8));
  }
  canvas.drawPath(
      Path()
        ..moveTo(28, 28)
        ..lineTo(28, 108)
        ..quadraticBezierTo(28, 124, 44, 124)
        ..lineTo(100, 124)
        ..quadraticBezierTo(116, 124, 116, 108)
        ..lineTo(116, 28),
      line);
  canvas.drawPath(
      Path()
        ..moveTo(28, 62)
        ..cubicTo(-2, 56, -2, 104, 28, 98),
      line);
  for (final x in [52.0, 72.0, 92.0]) {
    canvas.drawLine(Offset(x, 6), Offset(x, 26), line..strokeWidth = 6);
  }
}

void _ringLens(Canvas canvas, Size s) {
  final c = s.center(Offset.zero);
  canvas.drawCircle(c + const Offset(0, 8), 72,
      Paint()
        ..color = const Color(0x445C50A0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
  canvas.drawCircle(c, 74, Paint()..color = const Color(0xFFEDEBFC));
  canvas.drawCircle(
      c,
      54,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17
        ..color = const Color(0xFF9A88E4));
  canvas.drawCircle(c, 44, Paint()..color = const Color(0xFFF2F0FF));
  canvas.drawCircle(c, 19, Paint()..color = const Color(0xFF9A88E4));
  canvas.drawCircle(c, 7, Paint()..color = Colors.white);
  canvas.drawCircle(c + const Offset(-20, -22), 9, Paint()..color = Colors.white);
}

void _ruler(Canvas canvas, Size s) {
  final paint = Paint()
    ..color = _blue
    ..strokeWidth = 2.5;
  for (var i = 0; i <= 20; i++) {
    final x = 4 + i * 6.4;
    final long = i == 10;
    canvas.drawLine(Offset(x, long ? 10 : 15), Offset(x, long ? 33 : 29), paint);
  }
  canvas.drawPath(
      Path()
        ..moveTo(60, 1)
        ..lineTo(68, 8)
        ..lineTo(76, 1),
      paint..style = PaintingStyle.stroke);
}
