import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/native_bridge.dart';

/// Satu hasil ukur di satu tempat.
class TitikUkur {
  final DateTime waktu;
  final double lat, lon, altitude, akurasi;
  final int dbm;
  const TitikUkur(this.waktu, this.lat, this.lon, this.altitude, this.akurasi, this.dbm);
}

class Rekaman {
  final bool aktif, wifi;
  final List<TitikUkur> titik;

  /// Sebab titik terakhir tidak tercatat, bila ada.
  final String? galat;
  const Rekaman({this.aktif = false, this.wifi = false, this.titik = const [], this.galat});

  TitikUkur? get terbaik => titik.isEmpty
      ? null
      : titik.reduce((a, b) => b.dbm > a.dbm ? b : a);
}

/// Perekam tidak autoDispose: tetap jalan walau panel terminal ditutup.
class RekamNotifier extends Notifier<Rekaman> {
  static const maksimum = 2000;
  Timer? _timer;
  bool _sibuk = false;
  int _sesi = 0;

  @override
  Rekaman build() {
    ref.onDispose(() => _timer?.cancel());
    return const Rekaman();
  }

  /// Izin lokasi sudah harus diberikan oleh pemanggil.
  void mulai({required bool wifi}) {
    _timer?.cancel();
    _sesi++;
    _sibuk = false;
    state = Rekaman(aktif: true, wifi: wifi);
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _ambil());
    unawaited(_ambil());
  }

  void berhenti() {
    _timer?.cancel();
    _timer = null;
    _sesi++;
    state = Rekaman(wifi: state.wifi, titik: state.titik);
  }

  void hapus() {
    _timer?.cancel();
    _timer = null;
    _sesi++;
    state = const Rekaman();
  }

  void _gagal(String sebab) =>
      state = Rekaman(aktif: true, wifi: state.wifi, titik: state.titik, galat: sebab);

  Future<void> _ambil() async {
    if (_sibuk || !state.aktif) return;
    _sibuk = true;
    final sesi = _sesi;
    try {
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 10)));
      final s = await NativeBridge.sinyalSample(wifi: state.wifi, lat: p.latitude, lon: p.longitude);
      if (sesi != _sesi) return;
      final dbm = s['dbm'] as int?;
      if (p.isMocked) return _gagal('lokasi palsu (mock) diabaikan');
      if (p.accuracy > 50) return _gagal('GPS belum akurat (±${p.accuracy.round()} m)');
      if (dbm == null) return _gagal('kuat sinyal tidak terbaca');
      final titik = [
        ...state.titik,
        TitikUkur(DateTime.now(), p.latitude, p.longitude, p.altitude, p.accuracy, dbm),
      ];
      state = Rekaman(aktif: true, wifi: state.wifi, titik: titik);
      if (titik.length >= maksimum) berhenti();
    } catch (e) {
      if (sesi == _sesi) _gagal(NativeBridge.errText(e));
    } finally {
      if (sesi == _sesi) _sibuk = false;
    }
  }
}

final rekamProvider = NotifierProvider<RekamNotifier, Rekaman>(RekamNotifier.new);

String csvRekam(Rekaman r) => [
      'waktu,latitude,longitude,altitude_m,akurasi_m,dbm,jenis',
      for (final t in r.titik)
        '${t.waktu.toIso8601String()},${t.lat.toStringAsFixed(6)},${t.lon.toStringAsFixed(6)},'
            '${t.altitude.toStringAsFixed(1)},${t.akurasi.toStringAsFixed(1)},${t.dbm},'
            '${r.wifi ? 'wifi' : 'seluler'}',
      '',
    ].join('\n');

/// KML: koordinat ditulis bujur,lintang,tinggi.
String kmlRekam(Rekaman r) => [
      '<?xml version="1.0" encoding="UTF-8"?>',
      '<kml xmlns="http://www.opengis.net/kml/2.2"><Document>',
      '<name>Rekaman sinyal ${r.wifi ? 'WiFi' : 'seluler'}</name>',
      for (final t in r.titik)
        '<Placemark><name>${t.dbm} dBm</name>'
            '<description>${t.waktu.toIso8601String()} akurasi ${t.akurasi.round()} m</description>'
            '<Point><coordinates>${t.lon.toStringAsFixed(6)},${t.lat.toStringAsFixed(6)},'
            '${t.altitude.toStringAsFixed(1)}</coordinates></Point></Placemark>',
      '</Document></kml>',
      '',
    ].join('\n');
