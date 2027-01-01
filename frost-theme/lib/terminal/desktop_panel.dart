// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/native_bridge.dart';
import 'vnc_viewer.dart';
import '../secops/core/palette.dart';

/// Panel Desktop / VNC di dalam layar Terminal.
class DesktopPanel extends StatefulWidget {
  const DesktopPanel({super.key});

  @override
  State<DesktopPanel> createState() => _DesktopPanelState();
}

class _DesktopPanelState extends State<DesktopPanel> {
  Map<String, dynamic> _engine = {};
  bool _busy = false;
  String? _lastMsg;
  String? _vncPass;
  bool _showPass = false;

  static const _prefKey = 'frost_vnc_password';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    var pass = prefs.getString(_prefKey);
    if (pass == null || pass.isEmpty) {
      pass = _generatePass();
      await prefs.setString(_prefKey, pass);
    }
    if (mounted) setState(() => _vncPass = pass);
    await _refresh();
  }

  String _generatePass() {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> _refresh() async {
    try {
      final e = await NativeBridge.engineStatus();
      if (mounted) setState(() => _engine = e);
    } catch (_) {}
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

  Future<void> _ensureVnc() =>
      _run('Ensure VNC', () => NativeBridge.ensureVnc(password: _vncPass ?? ''));

  Future<void> _startDesktop() =>
      _run('Start Desktop', () => NativeBridge.startDesktop(password: _vncPass ?? ''));

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label disalin', style: TextStyle(color: P.ink)),
        backgroundColor: P.panel2,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rootfsOk = _engine['rootfsInstalled'] == true;
    final vnc = _engine['vnc'] == true;
    final prootOk = _engine['prootOk'] == true;
    final ssh = _engine['ssh'] == true;

    return ColoredBox(
      color: P.bg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 4,
                height: 22,
                decoration: BoxDecoration(
                  color: P.cyan,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'DESKTOP / VNC',
                style: TextStyle(
                  color: P.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              if (_busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: P.cyan),
                )
              else
                IconButton(
                  onPressed: _refresh,
                  icon: Icon(Icons.refresh_rounded, size: 20, color: P.dim),
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Status bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: P.panel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: P.line18),
            ),
            child: Row(
              children: [
                _StatusDot(label: 'proot', ok: prootOk),
                _StatusDot(label: 'rootfs', ok: rootfsOk),
                _StatusDot(label: 'VNC', ok: vnc),
                _StatusDot(label: 'SSH', ok: ssh),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Viewer area
          Container(
            height: 160,
            decoration: BoxDecoration(
              color: P.mapBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: vnc ? P.green.withOpacity(0.35) : P.line18),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                CustomPaint(painter: _GridPainter(), size: Size.infinite),
                Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: vnc
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: P.green.withOpacity(0.12),
                                border: Border.all(color: P.green.withOpacity(0.4)),
                              ),
                              child: Icon(Icons.desktop_windows_rounded, size: 36, color: P.green),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'VNC AKTIF',
                              style: TextStyle(
                                color: P.green,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '127.0.0.1:5901',
                              style: TextStyle(color: P.soft, fontSize: 12, fontFamily: 'monospace'),
                            ),
                            const SizedBox(height: 8),
                            FilledButton(
                              onPressed: _vncPass == null
                                  ? null
                                  : () => showDialog<void>(
                                        context: context,
                                        useSafeArea: false,
                                        builder: (_) => VncViewer(password: _vncPass!),
                                      ),
                              child: const Text('Buka desktop'),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.desktop_access_disabled_rounded, size: 40, color: P.steel),
                            const SizedBox(height: 10),
                            Text(
                              'DESKTOP OFFLINE',
                              style: TextStyle(
                                color: P.dim,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              rootfsOk
                                  ? 'Tekan Ensure VNC atau Start Desktop'
                                  : 'Rootfs belum terpasang',
                              style: TextStyle(color: P.faint, fontSize: 11),
                            ),
                          ],
                        ),
                )),
                Positioned(
                  top: 8,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (vnc ? P.green : P.steel).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      vnc ? 'LIVE' : 'IDLE',
                      style: TextStyle(
                        color: vnc ? P.green : P.dim,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          _ActionBtn(
            label: 'Siapkan desktop',
            icon: Icons.download_rounded,
            filled: false,
            enabled: !_busy && rootfsOk,
            onTap: () => _run('Menyiapkan desktop (bisa beberapa menit)', NativeBridge.setupDesktop),
          ),
          const SizedBox(height: 10),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: _ActionBtn(
                  label: 'Ensure VNC',
                  icon: Icons.desktop_windows_outlined,
                  filled: true,
                  enabled: !_busy && rootfsOk,
                  onTap: _ensureVnc,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionBtn(
                  label: 'Start Desktop',
                  icon: Icons.play_arrow_rounded,
                  filled: false,
                  enabled: !_busy && rootfsOk,
                  onTap: _startDesktop,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Credentials
          Container(
            decoration: BoxDecoration(
              color: P.panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: P.line18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Text(
                    'KREDENSIAL',
                    style: TextStyle(
                      color: P.dim,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                _CredRow(
                  label: 'Host',
                  value: '127.0.0.1',
                  mono: true,
                  onCopy: () => _copy('127.0.0.1', 'Host'),
                ),
                Divider(height: 1, color: P.line18, indent: 14, endIndent: 14),
                _CredRow(
                  label: 'Port',
                  value: '5901',
                  mono: true,
                  onCopy: () => _copy('5901', 'Port'),
                ),
                Divider(height: 1, color: P.line18, indent: 14, endIndent: 14),
                _CredRow(
                  label: 'Password',
                  value: _showPass ? (_vncPass ?? '—') : '••••••••',
                  mono: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          _showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          size: 18,
                          color: P.dim,
                        ),
                        onPressed: () => setState(() => _showPass = !_showPass),
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        icon: Icon(Icons.copy_rounded, size: 18, color: P.dim),
                        onPressed: _vncPass == null ? null : () => _copy(_vncPass!, 'Password'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (_lastMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: P.panel2,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: P.line18),
              ),
              child: SelectableText(
                _lastMsg!,
                style: TextStyle(
                  color: P.soft,
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  height: 1.4,
                ),
              ),
            ),

          if (!rootfsOk) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: P.orange.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: P.orange.withOpacity(0.25)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: P.orange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Rootfs belum terpasang. Pasang Alpine lewat layar Terminal.',
                      style: TextStyle(color: P.orange, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],

        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.label, required this.ok});
  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ok ? P.green : P.red.withOpacity(0.7),
              boxShadow: ok
                  ? [BoxShadow(color: P.green.withOpacity(0.45), blurRadius: 6)]
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: ok ? P.ink : P.dim,
              fontSize: 12,
              fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({
    required this.label,
    required this.icon,
    required this.filled,
    required this.enabled,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool filled;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = filled ? P.cyan.withOpacity(enabled ? 0.9 : 0.25) : P.panel2;
    final fg = filled
        ? (enabled ? P.bg : P.dim)
        : (enabled ? P.cyan : P.dim);
    final border = filled ? Colors.transparent : (enabled ? P.cyan.withOpacity(0.4) : P.line18);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CredRow extends StatelessWidget {
  const _CredRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.onCopy,
    this.trailing,
  });
  final String label;
  final String value;
  final bool mono;
  final VoidCallback? onCopy;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: TextStyle(color: P.dim, fontSize: 12)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: P.ink,
                fontSize: 13,
                fontFamily: mono ? 'monospace' : null,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null)
            trailing!
          else if (onCopy != null)
            IconButton(
              icon: Icon(Icons.copy_rounded, size: 18, color: P.dim),
              onPressed: onCopy,
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = P.line18
      ..strokeWidth = 0.5;
    const step = 24.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
