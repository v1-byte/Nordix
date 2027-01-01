import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/skin.dart';
import '../core/state.dart';

/// Satu elemen pada kanvas, memakai koordinat piksel gambar referensi
/// (kiri, atas, kanan, bawah).
class Box {
  const Box(this.left, this.top, this.right, this.bottom, this.child);
  final double left, top, right, bottom;
  final Widget child;
}

/// Kanvas berukuran tetap yang diskalakan ke layar, sehingga posisi
/// elemen selalu sama dengan gambar di HP mana pun.
class Stage extends StatelessWidget {
  const Stage({
    super.key,
    required this.width,
    required this.top,
    required this.bottom,
    required this.boxes,
  });

  final double width, top, bottom;
  final List<Box> boxes;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: width,
            height: bottom - top,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final b in boxes)
                  Positioned(
                    left: b.left,
                    top: b.top - top,
                    width: b.right - b.left,
                    height: b.bottom - b.top,
                    child: b.child,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kelompok elemen yang bisa diketuk sebagai satu tombol. Koordinat
/// anak-anaknya tetap memakai koordinat gambar referensi.
Box group(
  double left,
  double top,
  double right,
  double bottom,
  List<Box> children, {
  VoidCallback? onTap,
  VoidCallback? onLongPress,
}) {
  Widget content = Stack(
    clipBehavior: Clip.none,
    children: [
      for (final c in children)
        Positioned(
          left: c.left - left,
          top: c.top - top,
          width: c.right - c.left,
          height: c.bottom - c.top,
          child: c.child,
        ),
    ],
  );
  if (onTap != null || onLongPress != null) {
    content = Tap(onTap: onTap, onLongPress: onLongPress, child: content);
  }
  return Box(left, top, right, bottom, content);
}

/// Area ketuk tak terlihat di atas elemen.
Box hot(double l, double t, double r, double b, VoidCallback onTap) =>
    Box(l, t, r, b, Tap(onTap: onTap, child: const SizedBox.expand()));

/// [group] yang membuka aplikasi: ketuk membuka, tekan lama mengganti.
Box appGroup(BuildContext context, String slot, double left, double top, double right,
        double bottom, List<Box> children) =>
    slot == 'terminal' && !sudahLogin.value
        ? Box(left, top, right, bottom, const SizedBox.shrink())
        : group(left, top, right, bottom, children,
        onTap: () => openSlot(context, slot), onLongPress: () => assignSlot(context, slot));

/// Teks di tengah kotak, mengecil otomatis bila tidak muat.
class Label extends StatelessWidget {
  const Label(
    this.text, {
    super.key,
    required this.size,
    this.color = const Color(0xFF151515),
    this.weight = FontWeight.w400,
    this.spacing = 0,
    this.align = Alignment.center,
  });

  final String text;
  final double size, spacing;
  final Color color;
  final FontWeight weight;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: align,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontSize: size,
            color: color,
            fontWeight: weight,
            letterSpacing: spacing,
            height: 1.15,
          ),
        ),
      ),
    );
  }
}

/// Bagian yang digambar ulang setiap detik.
class Live extends StatelessWidget {
  const Live(this.builder, {super.key});
  final Widget Function(DateTime now) builder;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<DateTime>(
        valueListenable: clock,
        builder: (_, now, __) => builder(now),
      ),
    );
  }
}

/// Tombol dengan efek tertekan.
class Tap extends StatefulWidget {
  const Tap({super.key, required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap, onLongPress;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;

  void _set(bool value) => setState(() => _down = value);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.95 : 1,
        duration: const Duration(milliseconds: 90),
        child: widget.child,
      ),
    );
  }
}

/// Pintasan aplikasi: ketuk membuka, tekan lama mengganti.
class Shortcut extends StatelessWidget {
  const Shortcut(this.slot, {super.key, required this.child});
  final String slot;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () => openSlot(context, slot),
      onLongPress: () => assignSlot(context, slot),
      child: child,
    );
  }
}

final _icons = <String, Future<Uint8List?>>{};

/// Ikon asli aplikasi yang terpasang di HP; [fallback] bila belum terpasang.
class AppIcon extends StatelessWidget {
  const AppIcon(this.slot, {super.key, required this.fallback});
  final String slot;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final key = settings.shortcuts[slot] ?? slot;
    return FutureBuilder<Uint8List?>(
      future: _icons.putIfAbsent(key, () => Native.icon(key)),
      builder: (_, snap) {
        final bytes = snap.data;
        if (bytes == null) return FittedBox(child: fallback);
        return maskedIcon(bytes);
      },
    );
  }
}

const dragonImage = Image(
  image: AssetImage('assets/dragon.png'),
  fit: BoxFit.contain,
  filterQuality: FilterQuality.medium,
);
