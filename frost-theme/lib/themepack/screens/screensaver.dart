import 'dart:async';

import 'package:flutter/material.dart';

import '../core/skin.dart';
import '../core/state.dart';
import '../widgets/common.dart';

final saverOn = ValueNotifier<bool>(false);
const idleDelay = Duration(seconds: 30);

/// Menampilkan screensaver bila layar tidak disentuh selama [idleDelay].
class IdleSaver extends StatefulWidget {
  const IdleSaver({super.key, required this.child});
  final Widget child;

  @override
  State<IdleSaver> createState() => _IdleSaverState();
}

class _IdleSaverState extends State<IdleSaver> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(idleDelay, () {
      if (!mounted) return;
      // Jangan menutupi layar saat keyboard terbuka.
      if (View.of(context).viewInsets.bottom > 0) {
        _arm();
      } else {
        saverOn.value = true;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      saverOn.value = false;
      _arm();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        saverOn.value = false;
        _arm();
      },
      onPointerUp: (_) => _arm(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          ValueListenableBuilder<bool>(
            valueListenable: saverOn,
            builder: (_, on, __) => on ? const Screensaver() : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class Screensaver extends StatelessWidget {
  const Screensaver({super.key});

  @override
  Widget build(BuildContext context) {
    final color = skin.accent;
    final small = TextStyle(fontSize: 18, color: color);
    return Material(
      color: Colors.black,
      child: Live(
        // Posisi bergeser tiap menit agar layar tidak membekas.
        (now) => AnimatedAlign(
          duration: const Duration(seconds: 2),
          alignment: Alignment((now.minute % 3 - 1) * .25, (now.minute % 5 - 2) * .15),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 160, child: dragonImage),
              Text('${two(now.hour)}:${two(now.minute)}',
                  style: TextStyle(fontSize: 88, fontWeight: FontWeight.w200, color: color)),
              Text('${dayLong[now.weekday - 1]}, ${now.day} ${monthShort[now.month - 1]}',
                  style: small),
              const SizedBox(height: 8),
              Text('Baterai ${battery.value.level}%', style: small),
            ],
          ),
        ),
      ),
    );
  }
}
