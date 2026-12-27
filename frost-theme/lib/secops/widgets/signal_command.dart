// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/native_bridge.dart';
import '../core/palette.dart';
import '../core/terminal_engine.dart';
import '../state/prefs.dart';
import '../state/rekam.dart';
import '../state/signal.dart';
import '../state/ui_state.dart';

typedef Cetak = void Function(List<Line> lines);

Line _info(String s) => [Seg(s, P.ink)];
Line _ok(String s) => [Seg('[OK] ', P.green), Seg(s, P.ink)];
Line _err(String s) => [Seg('[ERR] ', P.red), Seg(s, P.ink)];
Line _baris(String k, String v) => [Seg('  ${k.padRight(9)}: ', P.dim), Seg(v, P.cyan)];

/// Perintah "sinyal ..." di konsol. Satu objek per konsol.
class PerintahSinyal {
  final WidgetRef ref;
  final Cetak cetak;
  bool _stop = false;

  PerintahSinyal(this.ref, this.cetak);

  void berhenti() {
    _stop = true;
    if (ref.read(rekamProvider).aktif) {
      ref.read(rekamProvider.notifier).berhenti();
      cetak([_ok('rekaman berhenti: ${ref.read(rekamProvider).titik.length} titik. Simpan: sinyal ekspor csv')]);
    }
  }

  /// Dipakai saat konsol ditutup: hentikan sapuan, biarkan rekaman jalan.
  void tutup() => _stop = true;

  static const bantuan = <(String, String)>[
    ('sinyal', 'cari menara, WiFi, dan posisi Anda'),
    ('sinyal arah', 'sapu arah sinyal seluler (putar badan)'),
    ('sinyal arah wifi', 'sapu arah WiFi yang tersambung'),
    ('sinyal rekam [wifi]', 'rekam kuat sinyal sambil bergerak'),
    ('sinyal rekam status', 'ringkasan rekaman dan titik terbaik'),
    ('sinyal rekam hapus', 'buang rekaman'),
    ('sinyal ekspor csv|kml', 'simpan rekaman ke folder Unduhan'),
    ('sinyal kunci KUNCI', 'simpan kunci OpenCelliD (posisi menara)'),
    ('sinyal tower LAT LON', 'isi posisi menara sendiri'),
    ('sinyal hapus', 'hapus penanda di peta'),
    ('sinyal stop', 'hentikan sapuan atau rekaman'),
  ];

  Future<void> jalankan(String raw) async {
    final p = raw.trim().split(RegExp(r'\s+'));
    final sub = p.length > 1 ? p[1].toLowerCase() : '';
    _stop = false;
    try {
      switch (sub) {
        case '':
        case 'scan':
          await _scan();
        case 'arah':
          await _arah(p.length > 2 && p[2].toLowerCase() == 'wifi');
        case 'rekam':
          await _rekam(p.length > 2 ? p[2].toLowerCase() : '');
        case 'ekspor':
          await _ekspor(p.length > 2 ? p[2].toLowerCase() : '');
        case 'kunci':
          await _kunci(p.length > 2 ? p[2] : '');
        case 'tower':
          await _manual(p.skip(2).toList());
        case 'hapus':
          ref.read(sinyalProvider.notifier).hapus();
          cetak([_ok('penanda sinyal dihapus')]);
        default:
          cetak([
            for (final (a, b) in bantuan) [Seg('  ${a.padRight(22)}', P.orange), Seg(b, P.ink)],
          ]);
      }
    } catch (e) {
      cetak([_err(NativeBridge.errText(e))]);
    }
  }

  Future<void> _rekam(String opsi) async {
    final n = ref.read(rekamProvider.notifier);
    final r = ref.read(rekamProvider);
    if (opsi == 'status') {
      final t = r.terbaik;
      cetak([
        _info('[REKAM] ${r.aktif ? 'berjalan' : 'berhenti'}, ${r.titik.length} titik'),
        if (r.galat != null) _info('  terakhir: ${r.galat}'),
        if (t != null) _baris('terbaik', '${t.dbm} dBm'),
        if (t != null) _baris('latitude', t.lat.toStringAsFixed(6)),
        if (t != null) _baris('longitude', t.lon.toStringAsFixed(6)),
      ]);
    } else if (opsi == 'hapus') {
      n.hapus();
      cetak([_ok('rekaman dibuang')]);
    } else if (opsi.isNotEmpty && opsi != 'wifi') {
      cetak([_info('pakai: sinyal rekam [wifi] | status | hapus')]);
    } else if (r.aktif) {
      cetak([_info('[REKAM] sudah berjalan. Hentikan: sinyal stop')]);
    } else if (r.titik.isNotEmpty) {
      // Rekaman lama tidak ditimpa diam-diam.
      cetak([_info('[REKAM] masih ada ${r.titik.length} titik. Ekspor dulu, lalu: sinyal rekam hapus')]);
    } else {
      await _posisi(); // memastikan GPS hidup dan izin diberikan
      n.mulai(wifi: opsi == 'wifi');
      _bukaPeta();
      cetak([
        _ok('merekam ${opsi == 'wifi' ? 'WiFi' : 'seluler'} tiap 3 detik. Biarkan aplikasi terbuka.'),
        _info('  berhenti: sinyal stop'),
      ]);
    }
  }

  Future<void> _ekspor(String format) async {
    if (format != 'csv' && format != 'kml') {
      cetak([_info('pakai: sinyal ekspor csv  |  sinyal ekspor kml')]);
      return;
    }
    final r = ref.read(rekamProvider);
    if (r.titik.isEmpty) {
      cetak([_info('[EKSPOR] belum ada rekaman. Mulai: sinyal rekam')]);
      return;
    }
    final w = DateTime.now().toIso8601String().substring(0, 19).replaceAll(RegExp(r'[-:]'), '');
    final lokasi = await NativeBridge.simpanUnduhan(
        'sinyal-$w.$format',
        format == 'csv' ? 'text/csv' : 'application/vnd.google-earth.kml+xml',
        format == 'csv' ? csvRekam(r) : kmlRekam(r));
    cetak([_ok('${r.titik.length} titik disimpan: $lokasi')]);
  }

  Future<void> _kunci(String k) async {
    final prefs = ref.read(sharedPrefsProvider);
    if (k.isEmpty) {
      cetak([_info('pakai: sinyal kunci KUNCI  |  sinyal kunci off')]);
      return;
    }
    if (k.toLowerCase() == 'off') {
      await prefs?.remove(openCellKey);
      cetak([_ok('kunci dihapus')]);
    } else {
      await prefs?.setString(openCellKey, k);
      cetak([_ok('kunci disimpan')]);
    }
  }

  Future<Position> _posisi() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Lokasi (GPS) mati. Nyalakan dulu.');
    }
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin != LocationPermission.whileInUse && izin != LocationPermission.always) {
      throw Exception('Izin lokasi ditolak.');
    }
    return Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 20)));
  }

  void _bukaPeta() => ref.read(panelsProvider.notifier).setWilayah(true);

  List<Line> _barisPosisi(Position pos) => [
        _baris('latitude', pos.latitude.toStringAsFixed(6)),
        _baris('longitude', pos.longitude.toStringAsFixed(6)),
        _baris('altitude', '${pos.altitude.toStringAsFixed(1)} m'),
        _baris('akurasi', '±${pos.accuracy.round()} m'),
      ];

  Future<void> _scan() async {
    cetak([_info('[SINYAL] membaca GPS, menara, dan WiFi ...')]);
    final pos = await _posisi();
    final data = await NativeBridge.sinyalScan();
    final cells = [for (final c in data['cells'] as List) Map<String, dynamic>.from(c as Map)];
    final wifi = [for (final w in data['wifi'] as List) Map<String, dynamic>.from(w as Map)];

    cetak([
      [Seg('── POSISI SAYA ──', P.cyan)],
      ..._barisPosisi(pos),
      [Seg('── MENARA SELULER (${data['operator']}) ──', P.cyan)],
      if (cells.isEmpty) _info('  tidak terbaca (SIM/jaringan tidak ada) ${data['cellError'] ?? ''}'),
      for (final c in cells.take(8))
        [
          Seg(c['serving'] == true ? '* ' : '  ', P.green),
          Seg('${c['radio']}'.padRight(5), P.orange),
          Seg(c['cid'] != null ? 'CID ${c['cid']} TAC ${c['area']} ' : 'PCI ${c['pci'] ?? '?'} ', P.ink),
          Seg(c['dbm'] == null ? '? dBm' : '${c['dbm']} dBm ${mutuSinyal(c['dbm'] as int, wifi: false)}', P.cyan),
        ],
      [Seg('── WIFI ──', P.cyan)],
      if (wifi.isEmpty) _info('  tidak ada hasil (WiFi mati?)'),
      for (final w in wifi.take(8))
        [
          Seg(w['connected'] == true ? '* ' : '  ', P.green),
          Seg('${w['dbm']} dBm ', P.cyan),
          Seg('${(w['mhz'] as int) > 4900 ? '5G ' : '2.4G '}', P.dim),
          Seg((w['ssid'] as String).isEmpty ? '(tersembunyi)' : w['ssid'] as String, P.ink),
        ],
    ]);

    final utama = cells
        .where((c) => c['serving'] == true && c['cid'] != null && c['mcc'] != null && c['mnc'] != null)
        .firstOrNull;
    final kunci = ref.read(sharedPrefsProvider)?.getString(openCellKey);
    Menara? menara;
    if (utama == null) {
      cetak([_info('[SINYAL] ID menara tidak tersedia; posisi menara tidak bisa dicari')]);
    } else if (kunci == null) {
      cetak([_info('[SINYAL] posisi menara butuh kunci: sinyal kunci KUNCI (gratis di opencellid.org)')]);
    } else {
      try {
        menara = await cariMenara(utama, kunci);
        if (menara == null) cetak([_info('[SINYAL] menara ini belum tercatat di OpenCelliD')]);
      } catch (e) {
        // Pesan galat bisa memuat URL berisi kunci.
        cetak([_err('gagal mencari menara: ${'$e'.replaceAll(kunci, '***')}')]);
      }
    }
    _petakan(pos, menara, dbm: utama?['dbm'] as int?, label: utama == null ? 'POSISI SAYA' : '${utama['radio']} ${data['operator']}');
  }

  void _petakan(Position pos, Menara? menara, {String label = '', int? dbm, double? arah}) {
    final saya = Titik(pos.latitude, pos.longitude);
    if (menara != null) {
      final d = jarakMeter(saya, menara.titik);
      final b = arahDerajat(saya, menara.titik);
      cetak([
        [Seg('── MENARA (perkiraan, ${menara.sumber}) ──', P.cyan)],
        _baris('latitude', menara.titik.lat.toStringAsFixed(6)),
        _baris('longitude', menara.titik.lon.toStringAsFixed(6)),
        _baris('jarak', d < 1000 ? '${d.round()} m' : '${(d / 1000).toStringAsFixed(2)} km'),
        _baris('arah', '${b.round()}° (${mataAngin(b)})'),
      ]);
    }
    ref.read(sinyalProvider.notifier).tampil(
        saya: saya,
        altitude: pos.altitude,
        akurasi: pos.accuracy,
        menara: menara,
        arah: arah,
        label: label,
        dbm: dbm);
    _bukaPeta();
    cetak([_ok('peta diperbarui & diperbesar otomatis — gulir ke panel Wilayah')]);
  }

  Future<void> _manual(List<String> a) async {
    final lat = a.length == 2 ? double.tryParse(a[0].replaceAll(RegExp(r',$'), '')) : null;
    final lon = a.length == 2 ? double.tryParse(a[1]) : null;
    if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) {
      cetak([_info('pakai: sinyal tower -5.147700 119.432700')]);
      return;
    }
    _petakan(await _posisi(), Menara(Titik(lat, lon), 'isian manual'), label: 'MENARA MANUAL');
  }

  Future<void> _arah(bool wifi) async {
    final pos = await _posisi();
    if (!await NativeBridge.sinyalKompas(true)) {
      cetak([_err('HP ini tidak punya sensor kompas/rotasi')]);
      return;
    }
    cetak([
      _info('[ARAH] pegang HP tegak di depan dada, punggung HP ke depan.'),
      _info('[ARAH] putar badan PELAN satu lingkaran penuh selama 40 detik.'),
    ]);
    final contoh = <(double, int)>[];
    try {
      for (var i = 1; i <= 80 && !_stop; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final s = await NativeBridge.sinyalSample(wifi: wifi, lat: pos.latitude, lon: pos.longitude);
        final h = s['heading'] as double?, dbm = s['dbm'] as int?;
        if (h != null && dbm != null) contoh.add((h, dbm));
        if (i % 10 == 0 && h != null) {
          cetak([_info('  ${i ~/ 2}s  ${h.round()}° ${mataAngin(h)}  ${dbm ?? '?'} dBm')]);
        }
      }
    } finally {
      await NativeBridge.sinyalKompas(false);
    }
    if (_stop) {
      cetak([_info('[STOP] sapuan dihentikan')]);
      return;
    }
    final hasil = arahTerkuat(contoh);
    if (hasil == null) {
      cetak([_info('[ARAH] belum meyakinkan: putaran kurang penuh atau sinyal hampir sama ke semua arah. Coba di tempat terbuka.')]);
      return;
    }
    cetak([
      _ok('terkuat ke arah ${hasil.arah.round()}° (${mataAngin(hasil.arah)}), beda ${hasil.selisih.toStringAsFixed(1)} dB'),
      _info('  catatan: perkiraan kasar (±45°), pantulan gedung bisa menipu'),
    ]);
    _petakan(pos, ref.read(sinyalProvider)?.menara,
        arah: hasil.arah,
        label: wifi ? 'ARAH WIFI' : 'ARAH SELULER',
        dbm: contoh.map((c) => c.$2).reduce((a, b) => a > b ? a : b));
  }
}
