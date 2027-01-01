import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tombol dengan respons sentuh: riak, sedikit mengecil, dan getar halus.
/// Getar mengikuti setelan "getaran saat disentuh" di Android; tidak butuh izin.
class Tekan extends StatefulWidget {
  const Tekan({super.key, required this.onTap, required this.child, this.decoration, this.radius = 18, this.label});

  final VoidCallback onTap;
  final Widget child;
  final BoxDecoration? decoration;
  final double radius;
  final String? label; // untuk pembaca layar, pada tombol tanpa teks

  @override
  State<Tekan> createState() => _TekanState();
}

class _TekanState extends State<Tekan> {
  bool _down = false;
  Timer? _lepas;

  // Ketukan cepat tetap terlihat: keadaan tertekan ditahan sebentar sebelum dilepas.
  void _highlight(bool v) {
    _lepas?.cancel();
    if (v) {
      if (mounted) setState(() => _down = true);
    } else {
      _lepas = Timer(const Duration(milliseconds: 90), () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  void dispose() {
    _lepas?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        child: AnimatedScale(
          scale: _down && !MediaQuery.disableAnimationsOf(context) ? .96 : 1,
          duration: const Duration(milliseconds: 90),
          child: Container(
            decoration: widget.decoration,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(widget.radius),
                splashFactory: InkRipple.splashFactory,
                splashColor: const Color(0x331783F5),
                highlightColor: const Color(0x1A101D3D),
                onHighlightChanged: _highlight,
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onTap();
                },
                child: widget.child,
              ),
            ),
          ),
        ),
      );
}
