import 'package:flutter/material.dart';

import '../core/native_bridge.dart';
import '../theme/nordix_theme.dart';

/// Dipakai dialog yang dibuka dari luar pohon widget (tombol panel).
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> matikanLauncher(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (await NativeBridge.exitLauncher()) return;
    // Masih launcher bawaan: pengguna harus memilih beranda lain dulu.
    messenger.showSnackBar(const SnackBar(
      content: Text('Pilih launcher lain sebagai beranda, lalu tekan Matikan lagi.'),
    ));
    await NativeBridge.openHomeSettings();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(NativeBridge.errText(e))));
  }
}

bool _open = false;

/// Menu Frost: matikan launcher.
Future<void> showPowerMenu(BuildContext context) async {
  if (_open) return;
  _open = true;
  final choice = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Pengaturan Frost'),
      children: [
        ListTile(
          leading: const Icon(Icons.power_settings_new),
          title: const Text('Matikan launcher'),
          onTap: () => Navigator.pop(c, 'matikan'),
        ),
        ListTile(leading: const Icon(Icons.close), title: const Text('Batal'), onTap: () => Navigator.pop(c)),
      ],
    ),
  );
  _open = false;
  if (!context.mounted) return;
  if (choice == 'matikan') await matikanLauncher(context);
}

/// Membuka menu bila aplikasi dipanggil lewat tombol panel.
class TileListener extends StatefulWidget {
  const TileListener({super.key, required this.child});
  final Widget child;

  @override
  State<TileListener> createState() => _TileListenerState();
}

class _TileListenerState extends State<TileListener> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    try {
      if (await NativeBridge.consumeHomeRequest()) bukaBerandaTema();
      if (!await NativeBridge.consumeMenuRequest()) return;
    } catch (_) {
      return; // saluran native tidak ada (tes)
    }
    final context = navigatorKey.currentState?.overlay?.context;
    if (context != null && context.mounted) await showPowerMenu(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
