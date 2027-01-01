import 'package:flutter/material.dart';

/// Ikon naga untuk tombol terminal (assets/icons/dragon.png).
class DragonIcon extends StatelessWidget {
  const DragonIcon({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/icons/dragon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Terminal',
      );
}
