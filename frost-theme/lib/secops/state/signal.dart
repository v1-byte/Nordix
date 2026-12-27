import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Satu titik di bumi.
class Titik {
  final double lat, lon;
  const Titik(this.lat, this.lon);
}

/// Menara dari basis data (perkiraan) atau diisi manual.
class Menara {
  final Titik titik;
  final String sumber;

  /// Radius perkiraan dalam meter, bila diketahui.
  final int? radius;
  const Menara(this.titik, this.sumber, {this.radius});
}

/// Hasil pencarian terakhir yang digambar di peta.
class Sinyal {
  final Titik? saya;
  final double? altitude, akurasi;
  final Menara? menara;

  /// Arah sinyal terkuat hasil sapuan kompas (derajat dari utara).
  final double? arah;
  final String label;
  final int? dbm;

  /// Naik tiap ada data baru agar peta menyesuaikan zoom.
  final int seq;

  const Sinyal(
      {this.saya,
      this.altitude,
      this.akurasi,
      this.menara,
      this.arah,
      this.label = '',
      this.dbm,
      this.seq = 0});
}

class SinyalNotifier extends Notifier<Sinyal?> {
  int _seq = 0;

  @override
  Sinyal? build() => null;

  void tampil(
          {Titik? saya,
          double? altitude,
          double? akurasi,
          Menara? menara,
          double? arah,
          String label = '',
          int? dbm}) =>
      state = Sinyal(
          saya: saya,
          altitude: altitude,
          akurasi: akurasi,
          menara: menara,
          arah: arah,
          label: label,
          dbm: dbm,
          seq: ++_seq);

  void hapus() => state = null;
}

final sinyalProvider = NotifierProvider<SinyalNotifier, Sinyal?>(SinyalNotifier.new);

const openCellKey = 'sinyal.opencellid';

double _rad(double d) => d * pi / 180;

/// Jarak lingkaran besar dalam meter.
double jarakMeter(Titik a, Titik b) {
  final h = pow(sin(_rad(b.lat - a.lat) / 2), 2) +
      cos(_rad(a.lat)) * cos(_rad(b.lat)) * pow(sin(_rad(b.lon - a.lon) / 2), 2);
  return 2 * 6371000 * asin(min(1.0, sqrt(h)));
}

/// Arah kompas dari [a] menuju [b], 0–360 derajat.
double arahDerajat(Titik a, Titik b) {
  final dl = _rad(b.lon - a.lon);
  final y = sin(dl) * cos(_rad(b.lat));
  final x = cos(_rad(a.lat)) * sin(_rad(b.lat)) -
      sin(_rad(a.lat)) * cos(_rad(b.lat)) * cos(dl);
  return (atan2(y, x) * 180 / pi + 360) % 360;
}

const _mata = ['U', 'TL', 'T', 'TG', 'S', 'BD', 'B', 'BL'];

String mataAngin(double derajat) => _mata[(((derajat + 22.5) % 360) ~/ 45)];

String mutuSinyal(int dbm, {required bool wifi}) {
  final batas = wifi ? const [-55, -67, -75] : const [-85, -100, -110];
  if (dbm >= batas[0]) return 'SANGAT KUAT';
  if (dbm >= batas[1]) return 'BAGUS';
  if (dbm >= batas[2]) return 'LEMAH';
  return 'SANGAT LEMAH';
}

/// Arah terkuat dari sapuan. Null bila putaran kurang lengkap atau bedanya
/// terlalu kecil untuk dipercaya.
({double arah, double selisih})? arahTerkuat(List<(double, int)> contoh) {
  final sektor = List.generate(8, (_) => <int>[]);
  for (final (h, dbm) in contoh) {
    sektor[((h + 22.5) % 360) ~/ 45].add(dbm);
  }
  final rata = <int, double>{
    for (var i = 0; i < 8; i++)
      if (sektor[i].isNotEmpty) i: sektor[i].reduce((a, b) => a + b) / sektor[i].length
  };
  if (rata.length < 6) return null;
  final urut = rata.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final selisih = urut.first.value - urut.last.value;
  if (selisih < 4) return null;
  return (arah: urut.first.key * 45.0, selisih: selisih);
}

/// Perkiraan posisi menara dari OpenCelliD. Null bila sel tidak tercatat.
Future<Menara?> cariMenara(Map<String, dynamic> sel, String kunci) async {
  final uri = Uri.https('opencellid.org', '/cell/get', {
    'key': kunci,
    'mcc': '${sel['mcc']}',
    'mnc': '${sel['mnc']}',
    'lac': '${sel['area']}',
    'cellid': '${sel['cid']}',
    'radio': '${sel['radio']}',
    'format': 'json',
  });
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final res = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 15));
    final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
    final data = jsonDecode(body);
    if (data is! Map) return null;
    final lat = data['lat'], lon = data['lon'];
    if (lat is num && lon is num) {
      return Menara(Titik(lat.toDouble(), lon.toDouble()), 'OpenCelliD',
          radius: (data['range'] as num?)?.toInt());
    }
    if (data['error'] != null) throw Exception('OpenCelliD: ${data['error']}');
    return null;
  } finally {
    client.close(force: true);
  }
}
