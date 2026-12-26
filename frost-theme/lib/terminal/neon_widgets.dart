import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../secops/core/palette.dart';

const _icons = <String, IconData>{
  'Esc': Icons.logout,
  'Tab': Icons.keyboard_tab,
  'Ctrl': Icons.keyboard_command_key,
  'Alt': Icons.alt_route,
  '↑': Icons.keyboard_arrow_up,
  '↓': Icons.keyboard_arrow_down,
  '←': Icons.keyboard_arrow_left,
  '→': Icons.keyboard_arrow_right,
  '^C': Icons.cancel_outlined,
  '^D': Icons.eject,
  '^Z': Icons.pause_circle_outline,
  '^L': Icons.cleaning_services,
  '⋯': Icons.apps,
  'Home': Icons.first_page,
  'End': Icons.last_page,
  'PgUp': Icons.keyboard_double_arrow_up,
  'PgDn': Icons.keyboard_double_arrow_down,
  'Mulai ulang': Icons.restart_alt,
  'Coba lagi': Icons.refresh,
  'Pasang Alpine Linux': Icons.download,
};

/// Tombol datar: mengecil dan berwarna saat ditekan, ikon berputar masuk.
class NeonChip extends StatefulWidget {
  const NeonChip({super.key, required this.label, required this.color, required this.onTap, this.on = false});

  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool on;

  @override
  State<NeonChip> createState() => _NeonChipState();
}

class _NeonChipState extends State<NeonChip> {
  bool _down = false;

  void _press(bool v) {
    if (mounted) setState(() => _down = v);
  }

  void _tap() {
    HapticFeedback.lightImpact();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final lit = _down || widget.on;
    final icon = _icons[widget.label];
    // tombol panah cukup ikon saja
    final iconOnly = const ['↑', '↓', '←', '→', '⋯'].contains(widget.label);
    final text = widget.label;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Center(
            widthFactor: 1,
            child: AnimatedScale(
              scale: _down ? .88 : 1,
              duration: const Duration(milliseconds: 90),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: lit ? c.withOpacity(.2) : P.panel,
                  border: Border.all(color: lit ? c : P.line18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null)
                    Icon(icon, size: iconOnly ? 17 : 14, color: c),
                  if (icon != null && !iconOnly) const SizedBox(width: 5),
                  if (!iconOnly) Text(text, style: mono(10, color: lit ? c : P.ink, w: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titik status berdenyut.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, required this.color, this.size = 9, this.animate = true});

  final Color color;
  final double size;
  final bool animate;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  void _sync() => widget.animate ? _c.repeat(reverse: true) : _c.stop();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PulseDot old) {
    super.didUpdateWidget(old);
    if (old.animate != widget.animate) _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [BoxShadow(color: widget.color, blurRadius: 2 + 9 * _c.value, spreadRadius: _c.value)],
          ),
        ),
      );
}
