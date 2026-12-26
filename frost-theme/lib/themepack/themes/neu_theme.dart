import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/state.dart';
import '../widgets/common.dart';
import '../widgets/digits.dart';
import '../widgets/painters.dart';

const _ink = Color(0xFF151515);
const _barStart = Color(0xFF8E86F2);
const _barEnd = Color(0xFFB0D4E2);

BoxDecoration _neu(double radius, {double depth = 1, bool circle = false}) => BoxDecoration(
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFECECEC), Color(0xFFE5E5E5)],
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFFFFFFFF),
          offset: Offset(-7 * depth, -14 * depth),
          blurRadius: 22 * depth,
        ),
        BoxShadow(
          color: const Color(0x38000000),
          offset: Offset(5 * depth, 16 * depth),
          blurRadius: 24 * depth,
        ),
      ],
    );

Widget _card(double radius, {double depth = 1}) =>
    DecoratedBox(decoration: _neu(radius, depth: depth));

/// Tema 1: neumorphic putih (kanvas 1040 x 2352).
class NeuTheme extends StatelessWidget {
  const NeuTheme({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFE8E8E8),
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => Stage(
          width: 1040,
          top: 130,
          bottom: 2090,
          boxes: [
            ..._header(context),
            ..._fortune(context),
            ..._tiles(context),
            ..._middle(context),
            ..._bottom(context),
            hot(81, 1296, 247, 1459, () => Native.open('battery')),
          ],
        ),
      ),
    );
  }

  // ── Jam analog, jam digital, cuaca ──
  List<Box> _header(BuildContext context) => [
        Box(81, 156, 969, 582, _card(56)),
        group(145, 204, 471, 530, [
          Box(145, 204, 471, 530, DecoratedBox(decoration: _neu(0, circle: true))),
          Box(145, 204, 471, 530, Live((now) => CustomPaint(painter: Draw((c, s) => _dial(c, s, now), key: now)))),
        ], onTap: () => Native.open('clock')),
        group(547, 197, 906, 374, [
          Box(547, 197, 906, 374, _card(56, depth: .7)),
          Box(585, 228, 870, 308, Live((now) => LineDigits(
                '${two(now.hour)}|${two(now.minute)}',
                height: 72,
                stroke: 6.5,
                color: _ink,
              ))),
          Box(570, 318, 885, 352,
              Live((now) => Label('${ymd(now)}      ${dayShort[now.weekday - 1]}', size: 27))),
        ], onTap: () => Native.open('calendar')),
        group(547, 411, 906, 539, [
          Box(547, 411, 906, 539, _card(40, depth: .7)),
          Box(575, 440, 735, 510, ValueListenableBuilder<Weather?>(
            valueListenable: weather,
            builder: (_, w, __) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w == null ? '--' : '${w.temp.round()}',
                      style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w300, color: _ink, height: 1.1)),
                  const Text('°C',
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w300, color: _ink, height: 1.1)),
                ],
              ),
            ),
          )),
          Box(793, 438, 875, 495, DecoratedBox(decoration: _neu(22, depth: .4))),
          Box(793, 438, 875, 495, ValueListenableBuilder<Weather?>(
            valueListenable: weather,
            builder: (_, w, __) => CustomPaint(
              painter: Draw((c, s) => _weatherIcon(c, s, w?.label ?? 'Sunny'), key: w?.label),
            ),
          )),
          Box(775, 500, 892, 530, ValueListenableBuilder<Weather?>(
            valueListenable: weather,
            builder: (_, w, __) => Label(w?.label ?? '...', size: 22),
          )),
        ], onTap: () => refreshWeather(force: true)),
      ];

  // ── Kartu zodiak ──
  List<Box> _fortune(BuildContext context) {
    const rows = ['RAM', 'Disk', 'Baterai'];
    return [
      group(81, 661, 486, 1227, [
        Box(81, 661, 486, 1227, _card(48)),
        Box(110, 698, 458, 756, Label(zodiac(settings.birth), size: 46)),
        Box(110, 757, 458, 791, Label(ymd(settings.birth), size: 26)),
        Box(124, 814, 444, 1181, _card(36, depth: .6)),
        const Box(154, 866, 420, 896, Label('Status HP (terpakai)', size: 22, align: Alignment.centerLeft)),
        for (var i = 0; i < rows.length; i++) ...[
          Box(154, 926.0 + i * 55, 219, 954.0 + i * 55,
              Label(rows[i], size: 22, align: Alignment.centerLeft)),
          Box(222, 929.0 + i * 55, 408, 951.0 + i * 55,
              Live((_) => _Bar([usedRatio('ram'), usedRatio('disk'), battery.value.level / 100][i]))),
        ],
      ], onTap: () => openProfile(context)),
    ];
  }

  // ── Profil, Terminal, File ──
  List<Box> _tiles(BuildContext context) => [
        group(550, 661, 722, 862, [
          Box(550, 661, 722, 862, _card(44)),
          const Box(560, 678, 712, 714, Label('Profil', size: 30)),
          Box(594, 736, 678, 828, CustomPaint(
              painter: Draw((c, s) => drawPerson(c, s, const Color(0xFF9CC8F2), const Color(0xFF8A7FE8))))),
        ], onTap: () => openProfile(context)),
        appGroup(context, 'terminal', 798, 661, 969, 862, [
          Box(798, 661, 969, 862, _card(44)),
          const Box(806, 678, 961, 714, Label('Terminal', size: 30)),
          const Box(826, 718, 940, 857, dragonImage),
        ]),
        appGroup(context, 'files', 550, 916, 969, 1227, [
          Box(550, 916, 969, 1227, _card(44)),
          Box(733, 948, 796, 1006, CustomPaint(painter: Draw(_folder))),
          const Box(570, 1022, 960, 1062, Label('File management', size: 31)),
          Box(590, 1078, 930, 1190, _card(30, depth: .6)),
          Box(610, 1100, 910, 1130, Live((_) => _Bar(usedRatio('disk')))),
        Box(610, 1140, 910, 1178, Live((_) => Label(diskFree(), size: 24))),
        ]),
      ];

  // ── Baterai, tanggal ──
  List<Box> _middle(BuildContext context) {
    const centers = [401.0, 521.0, 642.0, 763.0, 886.0];
    return [
      group(81, 1296, 247, 1459, [
        Box(81, 1296, 247, 1459, _card(40)),
        Box(106, 1320, 222, 1436, DecoratedBox(decoration: _neu(0, depth: .5, circle: true))),
        Box(100, 1314, 228, 1442, ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => CustomPaint(painter: Draw((c, s) => _ring(c, s, b.level), key: b)),
        )),
        Box(144, 1344, 184, 1380, ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => FittedBox(
            child: Icon(Icons.bolt, color: b.charging ? const Color(0xFF3BAA5C) : const Color(0xFF444444)),
          ),
        )),
        Box(122, 1381, 206, 1407, ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => Label('${b.level}%', size: 21),
        )),
      ]),
      group(320, 1296, 969, 1459, [
        Box(320, 1296, 969, 1459, _card(44)),
        for (var i = 0; i < 5; i++)
          Box(centers[i] - 43, 1332, centers[i] + 43, 1418, Live((now) {
            final day = DateTime(now.year, now.month, now.day + i - 2).day;
            final today = i == 2;
            return DecoratedBox(
              decoration: today
                  ? const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFA6B2D6), Color(0xFF78ACF2)],
                      ),
                    )
                  : _neu(0, depth: .5, circle: true),
              child: Label('$day', size: 44, color: today ? Colors.white : _ink),
            );
          })),
      ], onTap: () => Native.open('calendar')),
    ];
  }

  // ── Telepon, aplikasi, kamera, progres, kutipan ──
  List<Box> _bottom(BuildContext context) => [
        appGroup(context, 'phone', 81, 1528, 247, 1690, [
          Box(81, 1528, 247, 1690, _card(44)),
          Box(124, 1570, 205, 1644, CustomPaint(painter: Draw(_phone))),
        ]),
        group(320, 1528, 486, 1690, [
          Box(320, 1528, 486, 1690, _card(44)),
          for (final o in const [Offset(366, 1572), Offset(408, 1572), Offset(366, 1615), Offset(408, 1615)])
            Box(o.dx, o.dy, o.dx + 31, o.dy + 31, const DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(9)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF9A9A9A), Color(0xFF1C1C1C)],
                ),
                boxShadow: [BoxShadow(color: Color(0x44000000), offset: Offset(0, 5), blurRadius: 7)],
              ),
            )),
        ], onTap: () => openDrawer(context)),
        appGroup(context, 'camera', 81, 1757, 486, 1920, [
          Box(81, 1757, 486, 1920, _card(44)),
          Box(117, 1778, 237, 1898, CustomPaint(painter: Draw(_lens))),
          const Box(262, 1818, 462, 1858, Label('CAMERA', size: 28, spacing: 8)),
        ]),
        group(550, 1528, 969, 1920, [
          Box(550, 1528, 969, 1920, _card(48)),
          ..._progress(1585, 'This year', 'd', (n) => (dayOfYear(n), dayOfYear(n) / daysInYear(n.year))),
          ..._progress(1684, 'This month', 'd', (n) => (n.day, n.day / daysInMonth(n))),
          ..._progress(1785, 'Today', 'h', (n) => (n.hour, dayFraction(n))),
        ], onTap: () => Native.open('calendar')),
        group(81, 1985, 968, 2060, [
          Box(81, 1985, 968, 2060, _card(38, depth: .8)),
          Box(110, 2003, 940, 2042, Label(settings.quote, size: 27, color: const Color(0xFF444444))),
        ], onTap: () => openProfile(context)),
      ];

  List<Box> _progress(double y, String title, String unit, (int, double) Function(DateTime) read) => [
        Box(600, y, 918, y + 22, Live((now) => _Bar(read(now).$2))),
        Box(630, y + 38, 758, y + 68, Label(title, size: 24, align: Alignment.centerLeft)),
        Box(764, y + 39, 824, y + 66, DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0xFF666666),
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          child: Live((now) => Label('${read(now).$1}', size: 21, color: Colors.white)),
        )),
        Box(832, y + 38, 856, y + 68, Label(unit, size: 24)),
      ];
}

/// Bilah progres cekung dengan isi gradasi.
class _Bar extends StatelessWidget {
  const _Bar(this.value);
  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD6D6D6)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFDADADA), Color(0xFFF0F0F0)],
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.02, 1.0),
          heightFactor: 1,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(8)),
              gradient: LinearGradient(colors: [_barStart, _barEnd]),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Pelukis ─────────────────────────

void _dial(Canvas canvas, Size s, DateTime now) {
  final c = s.center(Offset.zero);
  final mark = Paint()
    ..color = const Color(0xFF444444)
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 12; i++) {
    final turn = i / 12;
    if (i % 3 == 0) {
      mark.strokeWidth = 6;
      canvas.drawLine(polar(c, 108, turn), polar(c, 123, turn), mark);
      canvas.drawCircle(polar(c, 97, turn), 3.5, mark);
    } else {
      mark.strokeWidth = 5;
      canvas.drawLine(polar(c, 106, turn), polar(c, 119, turn), mark);
    }
  }
  hand(canvas, c, hourTurn(now), 58, 7, const Color(0xFF6A6A6A));
  canvas.drawLine(
    c,
    polar(c, 92, minuteTurn(now)),
    Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(colors: [Color(0xFF8A86EE), Color(0xFFA9CFE6)])
          .createShader(Rect.fromCircle(center: c, radius: 92)),
  );
  hand(canvas, c, secondTurn(now), 95, 3, const Color(0xFF222222));
  canvas.drawCircle(c, 8, Paint()..color = Colors.white);
}

void _weatherIcon(Canvas canvas, Size s, String kind) {
  const top = Color(0xFFA29AF0), bottom = Color(0xFF66C8EA);
  if (kind == 'Sunny' || kind == 'Cloudy') {
    final sun = Paint()
      ..color = top
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    const center = Offset(53, 18);
    canvas.drawCircle(center, 9, sun);
    for (var i = 0; i < 8; i++) {
      canvas.drawLine(polar(center, 12.5, i / 8), polar(center, 16, i / 8), sun);
    }
  }
  final cloud = Path()
    ..addOval(Rect.fromCircle(center: const Offset(34, 30), radius: 15))
    ..addOval(Rect.fromCircle(center: const Offset(52, 35), radius: 11))
    ..addOval(Rect.fromCircle(center: const Offset(22, 36), radius: 10))
    ..addRRect(RRect.fromLTRBR(13, 31, 65, 46, const Radius.circular(8)));
  final paint = Paint()..shader = verticalShader(const Rect.fromLTWH(10, 14, 60, 34), top, bottom);
  canvas.drawPath(cloud, paint);
  final extra = Paint()
    ..color = bottom
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round;
  for (var x = 24.0; x <= 52; x += 14) {
    if (kind == 'Rain') canvas.drawLine(Offset(x, 49), Offset(x - 3, 54), extra);
    if (kind == 'Snow') canvas.drawCircle(Offset(x, 51), 2.5, extra);
  }
  if (kind == 'Storm') {
    canvas.drawPath(
      Path()
        ..moveTo(40, 42)
        ..lineTo(32, 50)
        ..lineTo(40, 49)
        ..lineTo(36, 56),
      Paint()
        ..color = const Color(0xFFF5A623)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
  }
}

void _folder(Canvas canvas, Size s) {
  final paint = Paint()
    ..shader = verticalShader(Offset.zero & s, const Color(0xFF9BE3F8), const Color(0xFF6A62EA));
  final path = Path()
    ..addRRect(RRect.fromLTRBR(0, 0, s.width * .48, 20, const Radius.circular(6)))
    ..addRRect(RRect.fromLTRBR(0, 7, s.width, s.height, const Radius.circular(8)));
  canvas.drawPath(path, paint);
  canvas.drawLine(
    Offset(s.width * .14, 17),
    Offset(s.width * .86, 17),
    Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round,
  );
}

void _equalizer(Canvas canvas, Size s) {
  const heights = <double>[52, 42, 80, 60, 24, 34, 40, 38, 24, 40, 80, 66, 70, 36, 52, 38, 70, 38, 26, 30, 16, 38, 62, 36];
  final paint = Paint()
    ..color = const Color(0xFF6B6B6B)
    ..strokeWidth = 9
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < heights.length; i++) {
    final x = 24.0 + i * 12.7;
    canvas.drawLine(Offset(x, 93 - heights[i] + 4.5), Offset(x, 93), paint);
  }
}

void _ring(Canvas canvas, Size s, int level) {
  final c = s.center(Offset.zero);
  final rect = Rect.fromCircle(center: c, radius: 58);
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10
    ..color = const Color(0xFFD8D8D8);
  canvas.drawCircle(c, 58, paint);
  paint
    ..color = Colors.black
    ..strokeCap = StrokeCap.round
    ..shader = verticalShader(rect, const Color(0xFFBE8CF2), const Color(0xFF6FA6EC));
  canvas.drawArc(rect, -1.5708, 6.2832 * level / 100, false, paint);
}

void _phone(Canvas canvas, Size s) {
  final paint = Paint()
    ..shader = verticalShader(Offset.zero & s, const Color(0xFF9BC4F2), const Color(0xFF6A9BE4));
  final handset = Path()
    ..moveTo(1, 24)
    ..cubicTo(1, -6, 80, -6, 80, 24)
    ..lineTo(80, 28)
    ..lineTo(58, 28)
    ..lineTo(58, 19)
    ..cubicTo(50, 15, 31, 15, 23, 19)
    ..lineTo(23, 28)
    ..lineTo(1, 28)
    ..close();
  final base = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(2, 74)
    ..cubicTo(3, 52, 15, 36, 27, 31)
    ..lineTo(27, 24)
    ..lineTo(33, 24)
    ..lineTo(33, 30)
    ..lineTo(48, 30)
    ..lineTo(48, 24)
    ..lineTo(54, 24)
    ..lineTo(54, 31)
    ..cubicTo(66, 36, 78, 52, 79, 74)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(40.5, 52), radius: 11));
  canvas.drawPath(handset, paint);
  canvas.drawPath(base, paint);
}

void _lens(Canvas canvas, Size s) {
  final c = s.center(Offset.zero);
  canvas.drawCircle(c + const Offset(0, 6), 58,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
  canvas.drawCircle(c, 60, Paint()..color = const Color(0xFFEDEDED));
  canvas.drawCircle(c, 50, Paint()..color = const Color(0xFF17161C));
  canvas.drawCircle(
      c,
      44,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFF4A4852));
  canvas.drawCircle(
    c,
    36,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(-.2, .2),
        colors: [Color(0xFF120A28), Color(0xFF5B3FA8), Color(0xFF2F6F86), Color(0xFF100D1C)],
        stops: [.15, .5, .78, 1],
      ).createShader(Rect.fromCircle(center: c, radius: 36)),
  );
  canvas.drawCircle(c, 12, Paint()..color = const Color(0xFF0B0716));
  canvas.drawCircle(c + const Offset(-13, -15), 7, Paint()..color = const Color(0x99FFFFFF));
  canvas.drawCircle(c + const Offset(14, 12), 3.5, Paint()..color = const Color(0x77D8B8FF));
}
