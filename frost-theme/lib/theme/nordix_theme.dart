import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/nordix_pages.dart' show openShell, toast;
import '../core/native_bridge.dart';
import '../secops/core/palette.dart';
import '../settings/power_menu.dart' show navigatorKey;
import '../themepack/core/actions.dart' show themeNames;
import '../themepack/core/skin.dart';
import '../themepack/core/state.dart';
import '../themepack/home.dart';
import '../themepack/screens/screensaver.dart';
import '../themepack/themes/jelly_theme.dart';
import '../themepack/themes/led_theme.dart';
import '../themepack/themes/neu_theme.dart';

const temaNordix = themeNames;
final temaAktif = ValueNotifier<int?>(null);

/// Warna S-Terminal mengikuti tema yang diterapkan.
void _warnaiTerminal() {
  if (temaAktif.value == null) return P.reset();
  final k = skin;
  P.apply(PaletteData.fromSeeds(accent1: k.accent, accent2: k.accent, neutral1: k.ink, dark: true));
}

Future<bool> _sinkronWallpaper() => NativeBridge.liveWallpaper(
    settings.theme, skin.bg.toARGB32(), skin.accent.toARGB32(), skin.ink.toARGB32());

/// Wallpaper hidup ikut berganti saat tema atau warna LED diubah.
void _ikutiTema() {
  if (temaAktif.value != null) _sinkronWallpaper().catchError((Object _) => false);
}

/// Nama di tema = nama akun yang login di Nordix.
Future<void> _sinkronNama() async {
  final n = (await SharedPreferences.getInstance()).getString('user');
  sudahLogin.value = n != null;
  if (n != null && n != settings.name) settings.update(() => settings.name = n);
}

Future<void> muatTema() async {
  await settings.load();
  temaAktif.value = (await SharedPreferences.getInstance()).getInt('tema_tp');
  settings.addListener(_warnaiTerminal);
  settings.addListener(_ikutiTema);
  _warnaiTerminal();
  await _sinkronNama();
}

Widget _bungkus(BuildContext context, Widget child, [Size? size]) {
  var mq = MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling);
  if (size != null) mq = mq.copyWith(size: size, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero);
  return MediaQuery(
    data: mq,
    child: Theme(data: ThemeData(colorSchemeSeed: const Color(0xFF7BA6E8), useMaterial3: true), child: child),
  );
}

Route<void>? _beranda;

void bukaBerandaTema() {
  final nav = navigatorKey.currentState;
  if (nav == null || temaAktif.value == null) return;
  _sinkronNama();
  final lama = _beranda;
  if (lama != null && lama.isActive) {
    nav.popUntil((r) => r == lama);
    return;
  }
  nav.push(_beranda = MaterialPageRoute<void>(
    builder: (context) => _bungkus(context, const IdleSaver(child: TemaHome())),
  ));
}

/// Wallpaper mengikuti warna latar dan aksen tema yang dipilih.
Future<Uint8List> _wallpaper() async {
  final rec = ui.PictureRecorder();
  const area = Rect.fromLTWH(0, 0, 1080, 2400);
  final k = skin;
  Canvas(rec).drawRect(area, Paint()..shader = ui.Gradient.linear(area.topCenter, area.bottomCenter, [k.bg, Color.lerp(k.bg, k.accent, .5)!]));
  final image = await rec.endRecording().toImage(1080, 2400);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

class PratinjauTema extends StatefulWidget {
  const PratinjauTema(this.awal, {super.key});
  final int awal;
  @override
  State<PratinjauTema> createState() => _PratinjauState();
}

class _PratinjauState extends State<PratinjauTema> {
  late int i = widget.awal;
  bool sibuk = false;

  @override
  void initState() {
    super.initState();
    semula = settings.theme;
    settings.theme = i;
    startClock();
    refreshBattery();
  }

  late final int semula;
  bool diterapkan = false;

  @override
  void dispose() {
    if (!diterapkan) settings.theme = semula;
    super.dispose();
  }

  Future<void> _terapkan() async {
    setState(() => sibuk = true);
    final nama = temaNordix[i];
    settings.theme = i;
    final warna = skin.accent;
    try {
      final hidup = await _sinkronWallpaper();
      // Gambar diam hanya sebagai cadangan; jangan menimpa wallpaper hidup yang sudah aktif.
      if (!hidup) await NativeBridge.setWallpaper(await _wallpaper());
      await (await SharedPreferences.getInstance()).setInt('tema_tp', i);
      temaAktif.value = i;
      settings.update(() => settings.theme = i);
      diterapkan = true;
      var status = 'tidak_didukung';
      try {
        status = await NativeBridge.statusSistem();
      } catch (e) {
        if (mounted) toast(context, NativeBridge.errText(e));
      }
      final sistem = switch (status) {
        'aktif' => 'Warna sistem Android diganti setelah jendela ini ditutup.',
        'belum' => 'Warna sistem Android belum aktif. Aktivasi cukup sekali, tanpa komputer.',
        _ => 'Warna sistem butuh Android 12 ke atas.',
      };
      final utama = await NativeBridge.isDefaultHome();
      if (!mounted) return;
      final aksi = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Tema $nama diterapkan'),
          content: SingleChildScrollView(
            child: Text('${hidup ? 'Wallpaper hidup sudah mengikuti tema.' : 'Agar tema berjalan di luar aplikasi, pasang wallpaper hidup lalu pilih "Layar beranda dan layar kunci".'}\n$sistem${utama ? '' : '\n\nUntuk ikon dan menu bertema, jadikan aplikasi ini beranda.'}'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Selesai')),
            if (!utama) TextButton(onPressed: () => Navigator.pop(c, 'beranda'), child: const Text('Jadikan beranda')),
            if (!hidup) FilledButton(onPressed: () => Navigator.pop(c, 'hidup'), child: const Text('Pasang wallpaper hidup')),
            if (status == 'belum')
              FilledButton(onPressed: () => Navigator.pop(c, 'aktifkan'), child: const Text('Aktifkan warna sistem')),
          ],
        ),
      );
      if (aksi == 'aktifkan') {
        if (mounted) await _aktifkan(warna);
        return;
      }
      // Paling akhir: mengganti warna sistem bisa membuat Android memuat ulang layar aplikasi.
      if (status == 'aktif') await NativeBridge.temaSistem(warna.toARGB32());
      if (aksi == 'hidup') {
        await NativeBridge.pickLiveWallpaper();
      } else if (aksi == 'beranda') {
        await NativeBridge.openHomeSettings();
      } else if (utama) {
        bukaBerandaTema();
      }
    } catch (e) {
      if (mounted) toast(context, NativeBridge.errText(e));
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  /// Aktivasi sekali lewat Debugging nirkabel, tanpa komputer dan tanpa APK lain.
  Future<void> _aktifkan(Color warna) async {
    final mulai = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Aktifkan warna sistem'),
        content: const SingleChildScrollView(
          child: Text('1. Sambungkan HP ke Wi-Fi.\n'
              '2. Di Opsi pengembang, aktifkan "Debugging nirkabel". Di Realme, aktifkan juga '
              '"Disable permission monitoring".\n'
              '3. Ketuk tulisan "Debugging nirkabel", lalu pilih "Sambungkan perangkat dengan kode penyambungan".\n'
              '4. Tanpa menutup dialog itu, tarik notifikasi Nordix dan kirim 6 digit kodenya.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Mulai')),
        ],
      ),
    );
    if (mulai != true) return;
    final hasil = await NativeBridge.mulaiAktivasi(warna.toARGB32());
    if (!mounted) return;
    if (hasil == 'izin_notifikasi') {
      toast(context, 'Nyalakan notifikasi Nordix, lalu tekan Terapkan lagi.');
    } else if (hasil == 'pengembang_mati') {
      toast(context, 'Ketuk "Nomor versi" 7 kali untuk membuka Opsi pengembang, lalu tekan Terapkan lagi.');
    }
  }

  Future<void> _asli() async {
    await (await SharedPreferences.getInstance()).remove('tema_tp');
    temaAktif.value = null;
    P.reset();
    try {
      await NativeBridge.stopLiveWallpaper();
    } catch (_) {
      // Wallpaper hidup tidak terpasang.
    }
    try {
      await NativeBridge.kembalikanSistem();
    } catch (_) {
      // Izin belum pernah diberikan.
    }
    try {
      await NativeBridge.clearOverlays();
    } catch (_) {
      // Tanpa Shizuku tidak ada overlay yang perlu dimatikan.
    }
    await NativeBridge.openHomeSettings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text('Pratinjau ${temaNordix[i]}'),
          actions: [IconButton(tooltip: 'Pengaturan', icon: const Icon(Icons.settings_outlined), onPressed: () => openShell(context, 1))],
        ),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: FittedBox(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: SizedBox(width: 360, height: 740, child: IgnorePointer(
                    child: _bungkus(context, Material(key: ValueKey(i), child: const [NeuTheme(), LedTheme(), JellyTheme()][i]), const Size(360, 740)),
                  )),
                ),
              ),
            ),
            Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
              for (var n = 0; n < temaNordix.length; n++)
                ChoiceChip(
                  label: Text(temaNordix[n]),
                  selected: n == i,
                  onSelected: (_) => setState(() => settings.theme = i = n),
                ),
            ]),
            FilledButton(onPressed: sibuk ? null : _terapkan, child: Text(sibuk ? 'Menerapkan...' : 'Terapkan')),
            TextButton(onPressed: sibuk ? null : _asli, child: const Text('Kembalikan beranda asli')),
          ]),
        ),
      );
}
