import 'dart:math';

import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/state.dart';
import '../widgets/common.dart';
import '../widgets/digits.dart';
import '../widgets/painters.dart';

const ledColors = [
  Color(0xFF5FE1F0),
  Color(0xFF6BF29A),
  Color(0xFFFFC14D),
  Color(0xFFFF7468),
  Color(0xFFC09BFF),
];

const _ink = Color(0xFF151515);

const _shadows = [
  BoxShadow(color: Colors.white, offset: Offset(-8, -8), blurRadius: 18),
  BoxShadow(color: Color(0x4D000000), offset: Offset(8, 12), blurRadius: 22),
];

BoxDecoration _box(double radius, {Color color = const Color(0xFFE7E7E9), Gradient? gradient}) =>
    BoxDecoration(
      color: gradient == null ? color : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: _shadows,
    );

Widget _panel(double radius, [Color color = const Color(0xFFE7E7E9)]) =>
    DecoratedBox(decoration: _box(radius, color: color));

const _circle = DecoratedBox(
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: Color(0xF2FFFFFF),
    boxShadow: [BoxShadow(color: Color(0x26000000), offset: Offset(0, 4), blurRadius: 10)],
  ),
);

/// Tema 2: jam LED digital (kanvas 1184 x 2080).
class LedTheme extends StatelessWidget {
  const LedTheme({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFE7E7E9),
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final led = ledColors[settings.ledColor % ledColors.length];
          return Stage(
            width: 1184,
            top: 0,
            bottom: 1925,
            boxes: [
              _time(led),
              const Box(520, 506, 665, 544, Label('Time', size: 30)),
              ..._date(led),
              _analog(),
              const Box(800, 1037, 940, 1075, Label('Clock', size: 30)),
              ..._shortcuts(context),
              _yearPill(led),
              _remaining(led),
              ..._buttons(context),
              ..._power(led),
              hot(103, 1752, 1082, 1897, () => Native.open('battery')),
              hot(620, 1151, 1077, 1362, () => Native.open('timer')),
            ],
          );
        },
      ),
    );
  }

  Box _time(Color led) {
    const centers = [180.0, 318.0, 458.0, 597.0, 738.0, 872.0, 1006.0];
    const names = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];
    return group(108, 16, 1075, 477, [
      Box(108, 16, 1075, 477, _panel(40, Colors.black)),
      for (var i = 0; i < 7; i++)
        Box(centers[i] - 48, 73, centers[i] + 48, 106, Live((now) => SegmentText(
              names[i],
              height: 31,
              cell: .6,
              gap: .14,
              slant: .18,
              color: now.weekday % 7 == i ? led : const Color(0xFF8FA6AE),
            ))),
      const Box(109, 149, 1074, 151, ColoredBox(color: Color(0xFF6D8C95))),
      const Box(109, 154, 1074, 155, ColoredBox(color: Color(0xFF39525A))),
      Box(135, 222, 225, 278, Live((now) => Label(now.hour < 12 ? 'AM' : 'PM', size: 46, color: led))),
      Box(258, 214, 915, 400, Live((now) => SegmentText(
            '${two(hour12(now))}:${two(now.minute)}',
            height: 182,
            cell: .59,
            gap: .25,
            slant: 0,
            color: led,
          ))),
      Box(938, 222, 1054, 292, Live((now) => SegmentText(
            two(now.second),
            height: 68,
            cell: .56,
            gap: .2,
            slant: 0,
            color: led,
          ))),
    ], onTap: () => Native.open('clock'));
  }

  List<Box> _date(Color led) => [
        group(108, 597, 573, 770, [
          Box(108, 597, 573, 770, _panel(38, Colors.black)),
          Box(132, 660, 549, 713, Live((now) => SegmentText(
                '${now.year} ${dayShort[now.weekday - 1].toUpperCase()}',
                height: 52,
                cell: .58,
                gap: .28,
                color: led,
              ))),
        ], onTap: () => Native.open('calendar')),
        const Box(270, 785, 410, 822, Label('Day', size: 30)),
        group(108, 845, 573, 1018, [
          Box(108, 845, 573, 1018, _panel(38, Colors.black)),
          Box(132, 906, 552, 961, Live((now) => SegmentText(
                '${monthShort[now.month - 1]} ${two(now.month)}-${two(now.day)}',
                height: 54,
                cell: .55,
                gap: .24,
                color: led,
              ))),
        ], onTap: () => Native.open('calendar')),
        const Box(270, 1037, 410, 1075, Label('Date', size: 30)),
      ];

  Box _analog() {
    Box number(String text, double x, double y) => Box(x - 30, y - 17, x + 30, y + 17,
        SegmentText(text, height: 33, cell: .56, gap: .18, slant: 0, color: _ink));
    return group(649, 596, 1077, 1019, [
      Box(649, 596, 1077, 1019, _panel(50)),
      number('12', 869, 645),
      number('3', 1043, 809),
      number('6', 870, 975),
      number('9', 695, 809),
      Box(649, 596, 1077, 1019, Live((now) => CustomPaint(painter: Draw((c, s) {
            const center = Offset(221, 214);
            final tick = Paint()
              ..color = _ink
              ..strokeWidth = 3.5;
            for (var i = 0; i < 12; i++) {
              if (i % 3 != 0) {
                c.drawLine(polar(center, 160, i / 12), polar(center, 180, i / 12), tick);
              }
            }
            hand(c, center + const Offset(2, 5), secondTurn(now), 150, 6, const Color(0x22000000), tail: 20);
            hand(c, center, secondTurn(now), 150, 6, Colors.white, tail: 20);
            hand(c, center, hourTurn(now), 78, 15, _ink, tail: 16);
            hand(c, center, minuteTurn(now), 130, 9, _ink, tail: 16);
            c.drawLine(polar(center, 36, hourTurn(now)), polar(center, 66, hourTurn(now)),
                Paint()
                  ..color = Colors.white
                  ..strokeWidth = 4
                  ..strokeCap = StrokeCap.round);
            c.drawCircle(center, 11, Paint()..color = _ink);
            c.drawCircle(center, 4.5, Paint()..color = const Color(0xFFE7E7E9));
          }, key: now)))),
    ], onTap: () => Native.open('clock'));
  }

  List<Box> _shortcuts(BuildContext context) => [
        group(114, 1155, 311, 1370, [
          Box(114, 1155, 311, 1370, DecoratedBox(
            decoration: _box(40,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFF3CC), Color(0xFFF9CE63)],
                )),
          )),
          const Box(155, 1180, 269, 1294, _circle),
          Box(179, 1201, 246, 1272, CustomPaint(
              painter: Draw((c, s) => drawPerson(c, s, const Color(0xFF3A3A3A), const Color(0xFF3A3A3A))))),
          const Box(125, 1302, 300, 1348, Label('Profil', size: 36, color: Color(0xFF333333))),
        ], onTap: () => openProfile(context)),
        appGroup(context, 'terminal', 114, 1402, 311, 1615, [
          Box(114, 1402, 311, 1615, DecoratedBox(
            decoration: _box(40,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFDFC), Color(0xFFFF9C8C)],
                )),
          )),
          const Box(155, 1428, 269, 1542, _circle),
          const Box(176, 1438, 248, 1532, dragonImage),
          const Box(122, 1550, 303, 1596, Label('Terminal', size: 36, color: Color(0xFF333333))),
        ]),
      ];

  Box _yearPill(Color led) => group(361, 1172, 546, 1615, [
        Box(361, 1172, 546, 1615, DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFE5E5E7),
            borderRadius: BorderRadius.circular(70),
            border: Border.all(color: Colors.white, width: 7),
            boxShadow: _shadows,
          ),
        )),
        Box(373, 1184, 534, 1603, Live((now) {
          final fraction = dayOfYear(now) / daysInYear(now.year);
          return ClipRRect(
            borderRadius: BorderRadius.circular(60),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: fraction.clamp(0.14, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: led, borderRadius: BorderRadius.circular(48)),
                ),
              ),
            ),
          );
        })),
        Box(390, 1198, 518, 1232,
            Live((now) => Label('${(dayOfYear(now) * 100 / daysInYear(now.year)).floor()}%', size: 30))),
        const Box(430, 1486, 478, 1532, FittedBox(child: Icon(Icons.hourglass_empty, color: _ink))),
        const Box(378, 1538, 530, 1578, Label('This year', size: 30)),
      ], onTap: () => Native.open('calendar'));

  Box _remaining(Color led) {
    int left(DateTime n) => 86400 - (n.hour * 3600 + n.minute * 60 + n.second);
    Box cell(double x, String unit, int Function(int) value) => group(x, 1221, x + 128, 1330, [
          Box(x, 1221, x + 92, 1330, const DecoratedBox(
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.all(Radius.circular(22))),
          )),
          Box(x + 10, 1252, x + 82, 1300, Live((now) => SegmentText(
                two(value(left(now))),
                height: 46,
                cell: .56,
                gap: .2,
                color: led,
              ))),
          Box(x + 98, 1284, x + 128, 1322, Label(unit, size: 34, color: const Color(0xFF666666))),
        ]);
    return group(620, 1151, 1077, 1362, [
      Box(620, 1151, 1077, 1362, _panel(40)),
      const Box(660, 1168, 990, 1204,
          Label('Remaining today', size: 30, color: Color(0xFF666666), align: Alignment.centerLeft)),
      cell(653, 'h', (s) => s ~/ 3600 % 24),
      cell(793, 'm', (s) => s ~/ 60 % 60),
      cell(936, 's', (s) => s % 60),
    ]);
  }

  List<Box> _buttons(BuildContext context) => [
        group(620, 1423, 809, 1680, [
          Box(620, 1423, 809, 1615, _panel(40)),
          Box(661, 1466, 769, 1570, CustomPaint(painter: Draw(_swap))),
          const Box(630, 1636, 800, 1678, Label('Colour', size: 32)),
        ], onTap: () => settings.update(() => settings.ledColor = (settings.ledColor + 1) % ledColors.length)),
        group(879, 1423, 1070, 1680, [
          Box(879, 1423, 1070, 1615, _panel(40)),
          Box(915, 1459, 1035, 1579, Transform.rotate(
            angle: pi / 4,
            child: const FittedBox(child: Icon(Icons.format_paint, color: Color(0xFF4A4A4A))),
          )),
          const Box(890, 1636, 1060, 1678, Label('Theme', size: 32)),
        ], onTap: () => pickTheme(context)),
      ];

  List<Box> _power(Color led) => [
        Box(150, 1752, 800, 1792, ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => Label(
            '▼   Current cell phone power ${b.level}%${b.charging ? ' ⚡' : ''}',
            size: 30,
            align: Alignment.centerLeft,
          ),
        )),
        Box(103, 1810, 1082, 1897, _panel(36, Colors.black)),
        Box(103, 1810, 1082, 1897, ValueListenableBuilder<BatteryInfo>(
          valueListenable: battery,
          builder: (_, b, __) => CustomPaint(painter: Draw((c, s) {
            final lit = (b.level / 4).round();
            for (var i = 0; i < 25; i++) {
              c.drawRect(
                Rect.fromLTWH(30 + i * 37.0, 20, 26, 47),
                Paint()..color = i < lit ? led : led.withOpacity(.14),
              );
            }
          }, key: (b, led))),
        )),
      ];
}

/// Ikon tukar warna: dua kotak dan dua panah melengkung.
void _swap(Canvas canvas, Size s) {
  final fill = Paint()..color = const Color(0xFF4A4A4A);
  canvas.drawRRect(RRect.fromLTRBR(56, 2, 106, 48, const Radius.circular(5)), fill);
  canvas.drawRRect(RRect.fromLTRBR(2, 56, 52, 102, const Radius.circular(5)), fill);
  final line = Paint()
    ..color = const Color(0xFF4A4A4A)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 9;
  canvas.drawPath(
      Path()
        ..moveTo(45, 13)
        ..quadraticBezierTo(17, 12, 18, 34),
      line);
  canvas.drawPath(
      Path()
        ..moveTo(3, 29)
        ..lineTo(33, 29)
        ..lineTo(18, 47)
        ..close(),
      fill);
  canvas.drawPath(
      Path()
        ..moveTo(63, 91)
        ..quadraticBezierTo(91, 92, 90, 70),
      line);
  canvas.drawPath(
      Path()
        ..moveTo(75, 75)
        ..lineTo(105, 75)
        ..lineTo(90, 57)
        ..close(),
      fill);
}
