import '../themepack/core/state.dart' show sudahLogin;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/native_bridge.dart';
import '../core/system_stats.dart';
import '../core/tekan.dart';
import '../secops/state/ui_state.dart';
import '../settings/power_menu.dart';
import '../theme/nordix_theme.dart';
import '../themepack/core/actions.dart' show openDrawer;
import 'auth_service.dart';
import 'favorit.dart';
import 'nordix_pages.dart';

const _gap = SizedBox(height: 16);
const _green = Color(0xFF13994A);
const _orange = Color(0xFFE8590C);
const _red = Color(0xFFD92D20);

TextStyle _s(double size, [FontWeight w = w5, Color c = kInk]) => TextStyle(fontSize: size, fontWeight: w, color: c);

Widget _img(String name, double width, double height) =>
    Image.asset('assets/nordix/$name.png', width: width, height: height, fit: BoxFit.contain);

String _gb(double bytes) => (bytes / 1e9).toStringAsFixed(1).replaceAll('.', ',');

// ===== BERANDA =====
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.name, required this.email});
  final String name, email;

  @override
  State<HomePage> createState() => _HomeState();
}

class _HomeState extends State<HomePage> with WidgetsBindingObserver {
  Map<String, dynamic> _device = {};
  bool? _rootfs;
  Timer? _timer;

  String get name => widget.name;
  String get email => widget.email;
  String get _version => '${_device['version'] ?? '-'}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final d = await NativeBridge.deviceInfo();
      final r = await NativeBridge.isRootfsInstalled();
      if (mounted) {
        setState(() {
          _device = d;
          _rootfs = r;
        });
      }
    } catch (_) {
      // Di luar Android tidak ada saluran native.
    }
  }

  Future<void> _native(Future<String> Function() action) async {
    try {
      final m = await action();
      if (mounted) toast(context, m);
    } catch (e) {
      if (mounted) toast(context, NativeBridge.errText(e));
    }
  }

  Future<String> _shizuku() async {
    final s = await NativeBridge.shizukuStatus();
    if (s['available'] != true) return 'Shizuku belum berjalan';
    if (s['granted'] == true) return 'Shizuku aktif dan diizinkan';
    await NativeBridge.shizukuRequest();
    return 'Meminta izin Shizuku...';
  }

  /// Buka shell Linux dan jalankan [perintah]. Sesudah kembali, tampilan
  /// S-Terminal dipulihkan supaya tombol "Buka Terminal" berperilaku seperti semula.
  Future<void> _jalankan(String perintah) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final sebelum = container.read(hubViewProvider);
    final hub = container.read(hubViewProvider.notifier)..set(SHubView.linux);
    await openShell(context, 0, perintah);
    hub.set(sebelum);
  }

  /// Semua aplikasi Android, ditampilkan dengan gaya tema yang aktif.
  void _apps() => openDrawer(context);

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(title: const Text('Keluar dari Nordix?'), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar')),
      ]),
    );
    if (ok != true) return;
    await AuthService.signOut();
    final p = await SharedPreferences.getInstance();
    await p.remove('user');
    sudahLogin.value = false;
    await p.remove('email');
    if (context.mounted) Navigator.pushAndRemoveUntil(context, MaterialPageRoute<void>(builder: (_) => const LoginPage()), (_) => false);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<SystemSnapshot>(
        stream: SystemStatsService.instance.stream,
        initialData: SystemStatsService.instance.last,
        builder: (context, snap) => _page(context, snap.data),
      );

  Widget _page(BuildContext context, SystemSnapshot? stats) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFF0F2FC),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, size) {
              // Lebar (tablet / mendatar) = dua kolom.
              final wide = size.maxWidth >= 720;
              final utama = <Widget>[
                _statusCards(stats),
                _gap,
                _terminalCard(),
                _gap,
                FavoritSection(onRun: _jalankan),
              ];
              final lain = <Widget>[_profileCard(stats), _gap, _themeCard(), _gap, _logoutCard()];
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 960 : 560),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ..._top(),
                      _gap,
                      if (wide)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: utama)),
                          const SizedBox(width: 16),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lain)),
                        ])
                      else ...[...utama, _gap, ...lain],
                      _gap,
                      _footer(),
                    ]),
                  ),
                ),
              );
            }),
          ),
        ),
      );

  /// Header, pencarian, sapaan, dan label status.
  List<Widget> _top() {
    final linux = _rootfs;
    return [
      Row(children: [
        _img('logo_h', 44, 45),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Nordix', style: _s(24, w8)),
            Text('Dibuat oleh WAI AI ✦', style: _s(12)),
          ]),
        ),
        Tekan(
          label: 'Matikan launcher',
          radius: 24,
          decoration: kartu(24),
          onTap: () => matikanLauncher(context),
          child: const SizedBox(width: 45, height: 45, child: Icon(Icons.remove, color: kInk)),
        ),
        const SizedBox(width: 8),
        _img('avatar_top', 52, 52),
      ]),
      const SizedBox(height: 12),
      Tekan(
        onTap: _apps,
        radius: 26,
        decoration: kartu(26),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(children: [
            const Icon(Icons.search, color: kInk),
            const SizedBox(width: 10),
            Expanded(child: Text('Cari aplikasi...', style: _s(15, w5, const Color(0xFF6E7889)))),
          ]),
        ),
      ),
      _gap,
      Text('Selamat datang kembali,', style: _s(26, w8)),
      Text.rich(
        const TextSpan(text: 'di ', children: [TextSpan(text: 'Nordix', style: TextStyle(color: kBlue)), TextSpan(text: '.')]),
        style: _s(26, w8),
      ),
      const SizedBox(height: 6),
      Text('Semua sistem Linux kamu siap digunakan. Pilih apa yang ingin kamu lakukan.', style: _s(14, w5, kSub)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _pill(
          Icons.circle,
          linux == null ? 'Memeriksa...' : linux ? 'Linux terpasang' : 'Linux belum dipasang',
          iconColor: linux == null ? kGrey : linux ? _green : _orange,
        ),
        _pill(Icons.laptop_mac, 'Kernel ${'${_device['kernel'] ?? '-'}'.split('-').first}'),
      ]),
    ];
  }

  /// Label bulat; dengan [onTap] menjadi tombol.
  Widget _pill(IconData icon, String text, {Color iconColor = kInk, VoidCallback? onTap}) {
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: onTap == null ? 8 : 11),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: icon == Icons.circle ? 14 : 18, color: iconColor),
        const SizedBox(width: 8),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: _s(13))),
      ]),
    );
    return onTap == null
        ? Container(decoration: kartu(18), child: content)
        : Tekan(onTap: onTap, decoration: kartu(18), child: content);
  }

  /// Kartu RAM, baterai, dan suhu (suhu sensor baterai, bukan CPU).
  Widget _statusCards(SystemSnapshot? stats) {
    final ram = stats?.ram, ramTotal = stats?.ramTotal;
    final battery = stats?.battery, temp = stats?.batteryTemp;
    final charging = stats?.charging ?? false;
    final missing = stats == null ? 'Membaca...' : 'Tidak terbaca';
    final low = battery != null && battery <= .2 && !charging;
    final tempColor = temp == null || temp < 40 ? _green : temp < 45 ? _orange : _red;

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _statCard(
          Icons.memory,
          'RAM',
          ram == null ? '-' : '${(ram * 100).round()}%',
          ram == null || ramTotal == null ? missing : '${_gb(ramTotal * ram)} / ${_gb(ramTotal)} GB',
          kBlue,
          ram,
        ),
        const SizedBox(width: 8),
        _statCard(
          charging ? Icons.battery_charging_full : Icons.battery_std,
          'Baterai',
          battery == null ? '-' : '${(battery * 100).round()}%',
          battery == null
              ? missing
              : !charging
                  ? 'Tidak mengisi'
                  : battery >= 1 ? 'Penuh' : 'Mengisi',
          low ? _red : _green,
          battery,
        ),
        const SizedBox(width: 8),
        _statCard(
          Icons.thermostat,
          'Suhu',
          temp == null ? '-' : '${temp.toStringAsFixed(1).replaceAll('.', ',')}°C',
          temp == null ? missing : temp < 40 ? 'Baterai normal' : temp < 45 ? 'Baterai hangat' : 'Baterai panas',
          tempColor,
          temp == null ? null : (temp / 50).clamp(0.0, 1.0).toDouble(),
        ),
      ]),
    );
  }

  Widget _statCard(IconData icon, String title, String value, String note, Color color, double? fill) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: kartu(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 4),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _s(13, w5, kSub))),
            ]),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, softWrap: false, style: _s(22, w8))),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: fill ?? 0,
              minHeight: 5,
              color: color,
              backgroundColor: const Color(0xFFDCE1EE),
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: Text(note, softWrap: false, style: _s(12, w5, kSub))),
          ]),
        ),
      );

  Widget _terminalCard() => Container(
        padding: const EdgeInsets.all(16),
        decoration: kartu(24, glow: const Color(0x45FF9A5C)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _img('term', 56, 51),
                const SizedBox(height: 6),
                FittedBox(fit: BoxFit.scaleDown, child: Text('Terminal', style: _s(28, w8))),
              ]),
            ),
            _img('dragon', 118, 120),
          ]),
          Text('Buka terminal Linux lengkap dengan shell, perintah, dan akses penuh ke sistem.', style: _s(14, w5, kSub)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _pill(Icons.article_outlined, 'Alpine'),
            _pill(Icons.link, 'SSH', iconColor: kBlue, onTap: () => _native(NativeBridge.ensureSsh)),
            _pill(Icons.person_outline, 'Rootless', iconColor: kBlue, onTap: () => _native(_shizuku)),
          ]),
          const SizedBox(height: 14),
          Tekan(
            onTap: () => openShell(context),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2E9DFF), Color(0xFF0B68DC)]),
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0x661783F5), blurRadius: 12, offset: Offset(0, 5))],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('Buka Terminal', style: _s(16, w8, Colors.white)),
                const SizedBox(width: 10),
                const Icon(Icons.arrow_forward, size: 20, color: Colors.white),
              ]),
            ),
          ),
        ]),
      );

  Widget _profileCard(SystemSnapshot? stats) {
    final total = stats?.storageTotal, used = stats?.storage;
    final known = total != null && used != null;
    final online = _device['online'] == true;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: kartu(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Profil', style: _s(14, w8, kSub)),
        const SizedBox(height: 8),
        Row(children: [
          _img('avatar', 72, 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _s(18, w8)),
              Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: _s(13, w5, kSub)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: online ? const Color(0xFF1677C8) : const Color(0xFF6E7889),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(online ? '● Online' : '● Offline', style: _s(12, w8, Colors.white)),
                ),
                Text('Sesi aktif • Android ${_device['android'] ?? ''}', style: _s(12, w5, kSub)),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1C2D4D), Color(0xFF0D1730)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _img('db', 34, 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Penyimpanan', style: _s(13, w5, const Color(0xFFD8E2F5))),
                  Text(known ? '${_gb(total * used)} GB / ${_gb(total)} GB' : 'Membaca...', style: _s(18, w8, const Color(0xFF7FD0FF))),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: used ?? 0,
              minHeight: 8,
              color: const Color(0xFF3AA8FF),
              backgroundColor: const Color(0xFF0A1222),
              borderRadius: BorderRadius.circular(4),
            ),
            if (known) ...[
              const SizedBox(height: 8),
              Text('Ruang tersedia ${_gb(total * (1 - used))} GB', style: _s(13, w5, Colors.white)),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        for (final (icon, label, value) in [
          (Icons.person_outline, 'Nama', name),
          (Icons.how_to_reg_outlined, 'Status', 'Aktif'),
          (Icons.smartphone, 'Perangkat', '${_device['model'] ?? '-'}'),
          (Icons.inventory_2_outlined, 'Versi Nordix', 'v$_version'),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              Icon(icon, size: 20, color: kInk),
              const SizedBox(width: 10),
              Text(label, style: _s(14, w5, kSub)),
              const SizedBox(width: 12),
              Expanded(child: Text(value, textAlign: TextAlign.right, style: _s(14, w8, value == 'Aktif' ? _green : kInk))),
            ]),
          ),
      ]),
    );
  }

  void _pratinjau(int n) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PratinjauTema(n)));

  Widget _themeCard() => Container(
        padding: const EdgeInsets.all(12),
        decoration: kartu(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Tekan(
            onTap: () => _pratinjau(temaAktif.value ?? 1),
            child: Row(children: [
              _img('palette', 84, 71),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Theme', style: _s(20, w8)),
                  Text('Pilih tema untuk melihat pratinjau, lalu terapkan.', style: _s(13, w5, kSub)),
                ]),
              ),
              _img('chev', 32, 32),
            ]),
          ),
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.center, children: [
            for (var n = 0; n < temaNordix.length; n++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ActionChip(label: Text(temaNordix[n]), onPressed: () => _pratinjau(n)),
              ),
          ]),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: _apps, icon: const Icon(Icons.grid_view), label: const Text('Aplikasi bertema')),
        ]),
      );

  Widget _logoutCard() => Tekan(
        onTap: () => _logout(context),
        radius: 24,
        decoration: kartu(24, colors: const [Color(0xFFF4EEF3), Color(0xFFF9AF9E)], glow: const Color(0x55FF5A45)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            _img('logout', 52, 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Keluar', style: _s(18, w8)),
                Text('Akhiri sesi dan keluar dari Nordix dengan aman.', style: _s(13, w5, kSub)),
              ]),
            ),
            const SizedBox(width: 8),
            _img('arrow', 38, 38),
          ]),
        ),
      );

  Widget _footer() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _img('appicon', 15, 18),
        const SizedBox(width: 6),
        Flexible(child: Text('Nordix v$_version — Sistem Linux di Android kamu.', style: _s(12, w5, kSub))),
      ]);
}
