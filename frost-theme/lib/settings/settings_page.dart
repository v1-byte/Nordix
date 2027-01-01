import 'package:flutter/material.dart';

import '../core/native_bridge.dart';
import 'power_menu.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Map<String, dynamic> _s = {'available': false, 'granted': false};
  Map<String, dynamic> _engine = {};
  bool _busy = false;
  String? _lastMsg;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final s = await NativeBridge.shizukuStatus();
      final e = await NativeBridge.engineStatus();
      if (mounted) {
        setState(() {
          _s = s;
          _engine = e;
        });
      }
    } catch (_) {
      /* native belum siap */
    }
  }

  Future<void> _run(String label, Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _lastMsg = '$label…';
    });
    try {
      final msg = await action();
      if (mounted) setState(() => _lastMsg = msg);
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _lastMsg = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prootOk = _engine['prootOk'] == true;
    final rootfsOk = _engine['rootfsInstalled'] == true;
    final vnc = _engine['vnc'] == true;
    final ssh = _engine['ssh'] == true;
    final distro = _engine['distro']?.toString() ?? 'alpine';

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // --- Shizuku ---
        Card(
          child: ListTile(
            title: const Text('Shizuku'),
            subtitle: Text(_s['available'] == true
                ? (_s['granted'] == true
                    ? 'Aktif dan diizinkan'
                    : 'Aktif, belum diizinkan')
                : 'Belum berjalan. Mulai Shizuku lewat ADB nirkabel.'),
            trailing: FilledButton(
              onPressed: _s['available'] == true
                  ? () async {
                      await NativeBridge.shizukuRequest();
                      await _refresh();
                    }
                  : _refresh,
              child: Text(_s['available'] == true ? 'Izinkan' : 'Cek ulang'),
            ),
          ),
        ),

        // --- Engine / Linux ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Engine Linux', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _chip('proot', prootOk),
                    _chip('rootfs ($distro)', rootfsOk),
                    _chip('VNC :5901', vnc),
                    _chip('SSH', ssh),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonal(
                      onPressed: _busy
                          ? null
                          : () => _run('Install rootfs', () => NativeBridge.installRootfs()),
                      child: const Text('Install rootfs'),
                    ),
                    FilledButton.tonal(
                      onPressed: _busy || !rootfsOk
                          ? null
                          : () => _run('Ensure SSH', () => NativeBridge.ensureSsh()),
                      child: const Text('Ensure SSH'),
                    ),
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run('Wipe rootfs', () => NativeBridge.wipeRootfs()),
                      child: const Text('Wipe rootfs'),
                    ),
                    IconButton(
                      onPressed: _busy ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh status',
                    ),
                  ],
                ),
                if (_lastMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _lastMsg!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),

        const Card(
          child: ListTile(
            title: Text('Phantom process killer'),
            subtitle: Text(
              'Android 12+ bisa mematikan proses terminal. Lihat docs/SETUP.md untuk cara menonaktifkannya.',
            ),
          ),
        ),
        const Card(
          child: ListTile(
            title: Text('Frost Theme 0.1.0'),
            subtitle: Text(
              'Frostbyte Technologies · frostbyte.tech\nInnovate • Build • Connect',
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.power_settings_new),
            title: const Text('Matikan launcher'),
            subtitle: const Text('Tutup aplikasi Frost Theme'),
            onTap: () => matikanLauncher(context),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.add_box_outlined),
            title: const Text('Tombol di panel notifikasi'),
            subtitle: const Text('Tambahkan "Frost Menu" ke Pengaturan Cepat'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              var asked = false;
              try {
                asked = await NativeBridge.addTile();
              } catch (_) {}
              if (!asked) {
                messenger.showSnackBar(const SnackBar(
                  content: Text('Tarik panel, ketuk edit, lalu seret "Frost Menu" ke atas.'),
                ));
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool ok) {
    return Chip(
      avatar: Icon(
        ok ? Icons.check_circle : Icons.cancel,
        size: 18,
        color: ok ? Colors.greenAccent : Colors.redAccent,
      ),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}
