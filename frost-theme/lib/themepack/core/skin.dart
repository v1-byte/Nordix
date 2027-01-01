import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../themes/led_theme.dart' show ledColors;
import 'state.dart';

/// Gaya ikon, menu, dan screensaver untuk tiap tema.
class Skin {
  const Skin(this.bg, this.ink, this.accent, this.tile, this.shadows, this.round,
      {this.mono = false});
  final Color bg, ink, accent;
  final List<Color> tile;
  final List<BoxShadow> shadows;
  final double round;
  final bool mono;
}

Skin get skin {
  switch (settings.theme) {
    case 1:
      final led = ledColors[settings.ledColor % ledColors.length];
      return Skin(const Color(0xFF101416), led, led,
          const [Color(0xFF1C2326), Color(0xFF07090A)],
          [BoxShadow(color: led.withOpacity(.45), blurRadius: 8)], .22,
          mono: true);
    case 2:
      return const Skin(Color(0xFFFDEFF5), Color(0xFF5B3A56), Color(0xFFF28FB0),
          [Color(0xFFFFFFFF), Color(0xFFF7B6CF)],
          [BoxShadow(color: Color(0x55C46B92), blurRadius: 8, offset: Offset(0, 4))], .5);
    default:
      return const Skin(Color(0xFFE8E8E8), Color(0xFF151515), Color(0xFF7BA6E8),
          [Color(0xFFF9F9FB), Color(0xFFDDDDE1)],
          [
            BoxShadow(color: Colors.white, blurRadius: 6, offset: Offset(-3, -3)),
            BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(4, 4)),
          ],
          .28);
  }
}

ColorFilter _tint(Color c) {
  List<double> row(int v) => [v / 255 * .35, v / 255 * .9, v / 255 * .15, 0, 20];
  return ColorFilter.matrix([...row(c.red), ...row(c.green), ...row(c.blue), 0, 0, 0, 1, 0]);
}

/// Ikon asli aplikasi dengan bentuk (dan warna, di LED) mengikuti tema.
Widget maskedIcon(Uint8List bytes) {
  final k = skin;
  Widget image = Image.memory(bytes, gaplessPlayback: true, fit: BoxFit.cover);
  if (k.mono) image = ColorFiltered(colorFilter: _tint(k.accent), child: image);
  return FittedBox(
    child: SizedBox(
      width: 128,
      height: 128,
      child: ClipRRect(borderRadius: BorderRadius.circular(128 * k.round), child: image),
    ),
  );
}

/// Alas ikon bertema.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.size = 60});
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final k = skin;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: k.tile),
        borderRadius: BorderRadius.circular(size * k.round),
        boxShadow: k.shadows,
      ),
      child: child,
    );
  }
}
