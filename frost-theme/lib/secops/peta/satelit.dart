import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'peta_page.dart' show Garis;

/// Kode pemilik SATCAT -> (ISO, nama, lintang, bujur).
const negaraSat = <String, (String, String, double, double)>{
  'US': ('US', 'Amerika Serikat', 39, -98), 'PRC': ('CN', 'Tiongkok', 35, 104),
  'CIS': ('RU', 'Rusia/CIS', 60, 90), 'UK': ('GB', 'Inggris', 54, -2),
  'JPN': ('JP', 'Jepang', 36, 138), 'IND': ('IN', 'India', 22, 79),
  'FR': ('FR', 'Prancis', 46, 2), 'GER': ('DE', 'Jerman', 51, 10),
  'IT': ('IT', 'Italia', 42, 12), 'CA': ('CA', 'Kanada', 56, -106),
  'INDO': ('ID', 'Indonesia', -2, 118), 'MALA': ('MY', 'Malaysia', 4, 102),
  'SING': ('SG', 'Singapura', 1, 104), 'THAI': ('TH', 'Thailand', 15, 101),
  'VTNM': ('VN', 'Vietnam', 16, 107), 'RP': ('PH', 'Filipina', 13, 122),
  'LAOS': ('LA', 'Laos', 18, 103), 'SKOR': ('KR', 'Korea Selatan', 36, 128),
  'NKOR': ('KP', 'Korea Utara', 40, 127), 'ROC': ('TW', 'Taiwan', 24, 121),
  'AUS': ('AU', 'Australia', -25, 134), 'NZ': ('NZ', 'Selandia Baru', -41, 174),
  'PAKI': ('PK', 'Pakistan', 30, 69), 'BGD': ('BD', 'Bangladesh', 24, 90),
  'IRAN': ('IR', 'Iran', 32, 53), 'IRAQ': ('IQ', 'Irak', 33, 44),
  'ISRA': ('IL', 'Israel', 31, 35), 'TURK': ('TR', 'Turki', 39, 35),
  'SAUD': ('SA', 'Arab Saudi', 24, 45), 'UAE': ('AE', 'Uni Emirat Arab', 24, 54),
  'QAT': ('QA', 'Qatar', 25, 51), 'JOR': ('JO', 'Yordania', 31, 36),
  'EGYP': ('EG', 'Mesir', 27, 30), 'ALG': ('DZ', 'Aljazair', 28, 3),
  'MA': ('MA', 'Maroko', 32, -6), 'NIG': ('NG', 'Nigeria', 9, 8),
  'SAFR': ('ZA', 'Afrika Selatan', -29, 25), 'KEN': ('KE', 'Kenya', 0, 38),
  'ANG': ('AO', 'Angola', -12, 18), 'RWA': ('RW', 'Rwanda', -2, 30),
  'BRAZ': ('BR', 'Brasil', -10, -55), 'ARGN': ('AR', 'Argentina', -34, -64),
  'MEX': ('MX', 'Meksiko', 23, -102), 'CHLE': ('CL', 'Cile', -33, -71),
  'COL': ('CO', 'Kolombia', 4, -73), 'PERU': ('PE', 'Peru', -10, -76),
  'VENZ': ('VE', 'Venezuela', 7, -66), 'BOL': ('BO', 'Bolivia', -17, -64),
  'ECU': ('EC', 'Ekuador', -1, -78), 'SPN': ('ES', 'Spanyol', 40, -4),
  'POR': ('PT', 'Portugal', 39, -8), 'NETH': ('NL', 'Belanda', 52, 5),
  'BEL': ('BE', 'Belgia', 51, 4), 'LUXE': ('LU', 'Luksemburg', 50, 6),
  'SWTZ': ('CH', 'Swiss', 47, 8), 'ASRA': ('AT', 'Austria', 47, 14),
  'NOR': ('NO', 'Norwegia', 61, 9), 'SWED': ('SE', 'Swedia', 62, 15),
  'FIN': ('FI', 'Finlandia', 64, 26), 'DEN': ('DK', 'Denmark', 56, 10),
  'POL': ('PL', 'Polandia', 52, 19), 'CZCH': ('CZ', 'Ceko', 50, 15),
  'HUN': ('HU', 'Hungaria', 47, 19), 'GREC': ('GR', 'Yunani', 39, 22),
  'UKR': ('UA', 'Ukraina', 49, 31), 'BELA': ('BY', 'Belarus', 54, 28),
  'KAZ': ('KZ', 'Kazakhstan', 48, 67), 'AZER': ('AZ', 'Azerbaijan', 40, 48),
  'EST': ('EE', 'Estonia', 59, 26), 'LTU': ('LT', 'Lituania', 55, 24),
};

String bendera(String iso) =>
    String.fromCharCodes(iso.codeUnits.map((c) => 0x1F1E6 + c - 65));

class Sat {
  Sat(this.nama, this.pemilik, this.epoch, this.mm, this.e, this.i, this.raan,
      this.argp, this.m0);
  final String nama, pemilik;
  final DateTime epoch;
  final double mm, e, i, raan, argp, m0; // sudut dalam radian

  String norad = '', intl = '', luncur = '', lokasi = '';

  /// Perkiraan (Kepler + J2): (lintang, bujur, tinggi km).
  (double, double, double) posisi(DateTime now) {
    final dt = now.difference(epoch).inMilliseconds / 1000;
    final n = mm * 2 * pi / 86400;
    final a = pow(398600.4418 / (n * n), 1 / 3).toDouble();
    final k = 1.5 * 1.08263e-3 * pow(6378.137 / (a * (1 - e * e)), 2) * n;
    final m = (m0 + n * dt) % (2 * pi);
    var ea = m;
    for (var x = 0; x < 6; x++) {
      ea -= (ea - e * sin(ea) - m) / (1 - e * cos(ea));
    }
    final v = 2 * atan2(sqrt(1 + e) * sin(ea / 2), sqrt(1 - e) * cos(ea / 2));
    final u = argp + k * (2 - 2.5 * pow(sin(i), 2)) * dt + v;
    final hari = now.millisecondsSinceEpoch / 86400000 - 10957.5;
    final gmst = (280.46061837 + 360.98564736629 * hari) * pi / 180;
    final lon =
        atan2(cos(i) * sin(u), cos(u)) + raan - k * cos(i) * dt - gmst;
    return (
      asin(sin(i) * sin(u)) * 180 / pi,
      (lon * 180 / pi + 180) % 360 - 180,
      a * (1 - e * cos(ea)) - 6378.137
    );
  }
}

/// CelesTrak membatasi unduhan, jadi disimpan 2 jam.
Future<String> _ambil(String nama, String url) async {
  final f = File('${Directory.systemTemp.path}/$nama');
  final ada = await f.exists();
  if (ada && DateTime.now().difference(await f.lastModified()).inHours < 2) {
    return f.readAsString();
  }
  try {
    final r = await http.get(Uri.parse(url), headers: {
      'User-Agent': 'Nordix/1.0'
    }).timeout(const Duration(seconds: 90));
    if (r.statusCode != 200) throw Exception('CelesTrak ${r.statusCode}');
    await f.writeAsString(r.body);
    return r.body;
  } catch (_) {
    if (ada) return f.readAsString();
    rethrow;
  }
}

List<Sat> _urai((String, String) d) {
  final kat = {
    for (final r in jsonDecode(d.$2)) '${r['NORAD_CAT_ID']}': r as Map
  };
  final baris = const LineSplitter().convert(d.$1);
  final h = baris.first.split(',');
  final out = <Sat>[];
  for (final b in baris.skip(1)) {
    final c = b.split(',');
    if (c.length != h.length) continue;
    String s(String k) => c[h.indexOf(k)];
    double n(String k) => double.parse(s(k));
    double rad(String k) => n(k) * pi / 180;
    final id = s('NORAD_CAT_ID');
    final m = kat[id];
    out.add(Sat(s('OBJECT_NAME'), '${m?['OWNER'] ?? 'UNK'}', DateTime.parse('${s('EPOCH')}Z'),
        n('MEAN_MOTION'), n('ECCENTRICITY'), rad('INCLINATION'),
        rad('RA_OF_ASC_NODE'), rad('ARG_OF_PERICENTER'), rad('MEAN_ANOMALY'))
      ..norad = id
      ..intl = s('OBJECT_ID')
      ..luncur = '${m?['LAUNCH_DATE'] ?? '-'}'
      ..lokasi = '${m?['LAUNCH_SITE'] ?? '-'}');
  }
  // Geostasioner didahulukan: posisinya tetap di atas wilayah layanannya.
  out.sort((a, b) => (a.mm - 1.0027).abs().compareTo((b.mm - 1.0027).abs()));
  return out;
}

Future<List<Sat>> muatSatelit() async {
  final gp = await _ambil('sat_gp.csv',
      'https://celestrak.org/NORAD/elements/gp.php?GROUP=active&FORMAT=csv');
  final cat = await _ambil('sat_cat.json',
      'https://celestrak.org/satcat/records.php?GROUP=active&FORMAT=JSON');
  return compute(_urai, (gp, cat));
}

class SatelitView extends StatefulWidget {
  const SatelitView(
      {super.key, required this.dasar, required this.xy, required this.onTutup});
  final CustomPainter dasar;
  final Offset Function(double, double) xy;
  final VoidCallback onTutup;
  @override
  State<SatelitView> createState() => _SatelitViewState();
}

class _SatelitViewState extends State<SatelitView>
    with SingleTickerProviderStateMixin {
  late final anim =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..repeat();
  final tc = TransformationController();
  final detik = ValueNotifier(0);
  Timer? jam;
  List<Sat> sats = [], tampil = [];
  final per = <String, List<Sat>>{};
  List<String> kunci = [];
  List<Offset> titik = [];
  String pesan = '';
  bool semua = false; // tombol Satelit
  String? pilih;
  Sat? dipilih;

  @override
  void initState() {
    super.initState();
    jam = Timer.periodic(const Duration(seconds: 2), (_) {
      hitung();
      detik.value++;
    });
    muat();
  }

  @override
  void dispose() {
    jam?.cancel();
    anim.dispose();
    tc.dispose();
    detik.dispose();
    super.dispose();
  }

  Future<void> muat() async {
    setState(() => pesan = 'Memuat data satelit...');
    try {
      final d = await muatSatelit();
      if (!mounted) return;
      per.clear();
      for (final s in d) {
        (per[s.pemilik] ??= []).add(s);
      }
      sats = d;
      kunci = per.keys.toList()..sort();
      pesan = '';
      atur();
    } catch (_) {
      if (mounted) {
        setState(() => pesan = 'Data gagal dimuat. Ketuk di sini.');
      }
    }
  }

  /// Mati: 3 per negara. Nyala: seluruh satelit aktif.
  void atur() => setState(() {
        final k = pilih;
        if (k != null) {
          tampil = semua ? per[k]! : per[k]!.take(60).toList();
        } else {
          tampil = semua
              ? sats
              : [
                  for (final n in kunci)
                    if (negaraSat.containsKey(n)) ...per[n]!.take(3)
                ];
        }
        hitung();
        detik.value++;
      });

  void hitung() {
    final now = DateTime.now().toUtc();
    titik = [
      for (final s in tampil)
        () {
          final p = s.posisi(now);
          return widget.xy(p.$1.clamp(-60.0, 84.0), p.$2);
        }()
    ];
  }

  void ketuk(Offset o) {
    var jarak = 30 / tc.value.getMaxScaleOnAxis() + 8;
    Sat? s;
    for (var i = 0; i < titik.length; i++) {
      final d = (titik[i] - o).distance;
      if (d < jarak) {
        jarak = d;
        s = tampil[i];
      }
    }
    if (s != null) setState(() => dipilih = s);
  }

  void cari(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return;
    final i = sats.indexWhere((s) => s.nama.toLowerCase().contains(t));
    setState(() {
      if (i < 0) {
        pesan = '"$q" tidak ditemukan';
      } else {
        dipilih = sats[i];
        pesan = '';
      }
    });
  }

  String label(String k) {
    final n = negaraSat[k];
    return n == null ? k : '${bendera(n.$1)} ${n.$2}';
  }

  @override
  Widget build(BuildContext context) {
    final s = dipilih;
    return Theme(
        data: ThemeData.dark(useMaterial3: true),
        child: Material(
            color: const Color(0xff050b18),
            child: Stack(children: [
              Column(mainAxisSize: MainAxisSize.min, children: [
                AspectRatio(
                    aspectRatio: 16 / 9,
                    child: LayoutBuilder(
                        builder: (_, c) => InteractiveViewer(
                            transformationController: tc,
                            maxScale: 12,
                            child: FittedBox(
                                child: GestureDetector(
                                    onTapUp: (d) => ketuk(d.localPosition),
                                    child: CustomPaint(
                                        painter: widget.dasar,
                                        foregroundPainter: _SatPainter(
                                            anim,
                                            semua ? const [] : tampil,
                                            {for (final x in tampil) x.pemilik},
                                            kunci,
                                            widget.xy),
                                        child: CustomPaint(
                                            size: const Size(1600, 900),
                                            painter: _TitikPainter(
                                                this, c.maxWidth)))))))),
                Row(children: [
                  TextButton.icon(
                      onPressed: widget.onTutup,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Dunia')),
                  FilterChip(
                      avatar: const Icon(Icons.satellite_alt, size: 16),
                      label: const Text('Satelit'),
                      selected: semua,
                      onSelected: (v) {
                        semua = v;
                        atur();
                      }),
                  const SizedBox(width: 8),
                  Expanded(
                      child: GestureDetector(
                          onTap: sats.isEmpty ? muat : null,
                          child: Text(
                              pesan.isNotEmpty
                                  ? pesan
                                  : '${tampil.length} dari ${sats.length} satelit aktif',
                              style: const TextStyle(fontSize: 11)))),
                ]),
                SizedBox(
                    height: 48,
                    child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final k in [null, ...kunci])
                            Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                    selected: pilih == k,
                                    onSelected: (_) {
                                      pilih = k;
                                      atur();
                                    },
                                    label: Text(k == null
                                        ? 'Semua negara'
                                        : '${label(k)} (${per[k]!.length})'))),
                        ])),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextField(
                        onSubmitted: cari,
                        decoration: const InputDecoration(
                            isDense: true,
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Cari nama satelit'))),
              ]),
              if (s != null)
                Positioned.fill(
                    child: SketsaSatelit(
                        key: ValueKey(s.norad),
                        s: s,
                        pemilik: label(s.pemilik),
                        onTutup: () => setState(() => dipilih = null))),
            ])));
  }
}

/// Titik semua satelit (tombol nyala) dan nama tulisan tangan saat diperbesar.
class _TitikPainter extends CustomPainter {
  _TitikPainter(this.v, this.lebar)
      : super(repaint: Listenable.merge([v.tc, v.detik]));
  final _SatelitViewState v;
  final double lebar;

  @override
  void paint(Canvas canvas, Size size) {
    final z = v.tc.value.getMaxScaleOnAxis();
    final n = min(v.tampil.length, v.titik.length);
    if (v.semua) {
      final urut = {for (final (i, k) in v.kunci.indexed) k: i};
      final grup = <int, List<Offset>>{};
      for (var i = 0; i < n; i++) {
        (grup[urut[v.tampil[i].pemilik] ?? 0] ??= []).add(v.titik[i]);
      }
      for (final g in grup.entries) {
        canvas.drawPoints(
            PointMode.points,
            g.value,
            Paint()
              ..color =
                  HSVColor.fromAHSV(1, (g.key * 137.5) % 360, .75, 1).toColor()
              ..strokeWidth = 7 / sqrt(z)
              ..strokeCap = StrokeCap.round);
      }
    }
    if (z < 3) return;
    final k = 1600 / lebar;
    final lihat = Rect.fromPoints(v.tc.toScene(Offset.zero) * k,
        v.tc.toScene(Offset(lebar, lebar * 9 / 16)) * k);
    var jumlah = 0;
    for (var i = 0; i < n && jumlah < 100; i++) {
      if (!lihat.contains(v.titik[i])) continue;
      jumlah++;
      (TextPainter(
              text: TextSpan(
                  text: v.tampil[i].nama,
                  style: TextStyle(fontFamily: 'Tulisan', fontSize: 36 / z)),
              textDirection: TextDirection.ltr)
            ..layout())
          .paint(canvas, v.titik[i].translate(14 / z, -20 / z));
    }
  }

  @override
  bool shouldRepaint(_TitikPainter old) => true;
}

/// Detail satu satelit seperti sketsa pena.
class SketsaSatelit extends StatefulWidget {
  const SketsaSatelit(
      {super.key,
      required this.s,
      required this.pemilik,
      required this.onTutup});
  final Sat s;
  final String pemilik;
  final VoidCallback onTutup;
  @override
  State<SketsaSatelit> createState() => _SketsaSatelitState();
}

class _SketsaSatelitState extends State<SketsaSatelit> {
  static const tinta = Color(0xff2b2235);
  String? besar;

  Map<String, String> isi() {
    final s = widget.s, p = s.posisi(DateTime.now().toUtc());
    final a = pow(398600.4418 / pow(s.mm * 2 * pi / 86400, 2), 1 / 3);
    final orbit = s.e > .25
        ? 'HEO (lonjong)'
        : (s.mm - 1.0027).abs() < .01
            ? 'Geosinkron (GEO)'
            : a < 8378
                ? 'Rendah (LEO)'
                : 'Menengah atau tinggi';
    final laju = sqrt(398600.4418 * (2 / (p.$3 + 6378.137) - 1 / a));
    return {
      'Identitas':
          'Nama: ${s.nama}\nPemilik: ${widget.pemilik}\nNORAD: ${s.norad}\nKode internasional: ${s.intl}',
      'Posisi sekarang':
          'Lintang ${p.$1.toStringAsFixed(2)}°, bujur ${p.$2.toStringAsFixed(2)}°\nTinggi ${p.$3.round()} km\nKecepatan ±${laju.toStringAsFixed(2)} km/detik',
      'Orbit':
          'Jenis: $orbit\nPeriode ${(1440 / s.mm).toStringAsFixed(1)} menit\nInklinasi ${(s.i * 180 / pi).toStringAsFixed(2)}°\nApogee ${(a * (1 + s.e) - 6378.137).round()} km\nPerigee ${(a * (1 - s.e) - 6378.137).round()} km\nData orbit: ${s.epoch}',
      'Peluncuran': 'Tanggal: ${s.luncur}\nKode lokasi: ${s.lokasi}',
    };
  }

  @override
  Widget build(BuildContext context) => Material(
      color: const Color(0xf5e6d0da),
      child: DefaultTextStyle(
          style: const TextStyle(fontFamily: 'Tulisan', color: tinta),
          child: StreamBuilder(
              stream: Stream.periodic(const Duration(seconds: 1)),
              builder: (_, __) => LayoutBuilder(builder: (_, c) {
                    final w = c.maxWidth, h = c.maxHeight;
                    final kecil = besar == null;
                    const garis =
                        TextStyle(decoration: TextDecoration.underline);
                    return Stack(children: [
                      if (kecil) ...[
                        Positioned.fill(
                            child: CustomPaint(
                                painter: Garis(
                                    Offset(w * Garis.ax, h * Garis.ay), .93))),
                        Positioned(
                            left: 8,
                            right: w * (1 - Garis.ax) + 14,
                            bottom: h * (1 - Garis.ay) - 14,
                            child: Text(widget.s.nama,
                                textAlign: TextAlign.right,
                                style: garis.copyWith(fontSize: 18))),
                      ],
                      Positioned(
                          left: kecil ? w * .55 : 16,
                          right: 8,
                          top: kecil ? h * Garis.by - 20 : 40,
                          bottom: 6,
                          child: ListView(padding: EdgeInsets.zero, children: [
                            if (kecil)
                              Text('Detail',
                                  style: garis.copyWith(fontSize: 20)),
                            for (final e in isi().entries)
                              if (kecil || besar == e.key)
                                GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() => besar = e.key),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 8),
                                          Row(children: [
                                            Expanded(
                                                child: Text(e.key,
                                                    style: garis.copyWith(
                                                        fontSize:
                                                            kecil ? 13 : 22))),
                                            if (!kecil)
                                              TextButton(
                                                  onPressed: () => setState(
                                                      () => besar = null),
                                                  child: const Text('_',
                                                      style: TextStyle(
                                                          fontFamily: 'Tulisan',
                                                          color: tinta,
                                                          fontSize: 30))),
                                          ]),
                                          Text(e.value,
                                              style: TextStyle(
                                                  fontSize: kecil ? 11 : 17)),
                                        ])),
                          ])),
                      Positioned(
                          left: 0,
                          top: 0,
                          child: IconButton(
                              onPressed: widget.onTutup,
                              icon: const Icon(Icons.close, color: tinta))),
                    ]);
                  }))));
}

/// Sinyal memancar di negara pemilik, sorot ke satelit, ikon unik per pemilik.
class _SatPainter extends CustomPainter {
  _SatPainter(this.anim, this.sats, this.sinyal, this.kunci, this.xy)
      : super(repaint: anim);
  final Animation<double> anim;
  final List<Sat> sats;
  final Set<String> sinyal;
  final List<String> kunci;
  final Offset Function(double, double) xy;

  Color warna(int i) =>
      HSVColor.fromAHSV(1, (i * 137.5) % 360, .75, 1).toColor();

  void teks(Canvas c, String s, Offset o) => (TextPainter(
          text: TextSpan(text: s, style: const TextStyle(fontSize: 20)),
          textDirection: TextDirection.ltr)
        ..layout())
      .paint(c, o);

  /// Bentuk badan (5) x jumlah panel (3) x warna.
  void ikon(Canvas c, Offset o, int i) {
    final p = Paint()..color = warna(i);
    for (var k = 0; k <= i % 3; k++) {
      for (final s in [-1.0, 1.0]) {
        c.drawRect(
            Rect.fromCenter(
                center: o.translate(s * (13 + k * 8), 0),
                width: 6,
                height: 18.0 - k * 4),
            p);
      }
    }
    final sisi = [0, 4, 3, 4, 6][i % 5];
    if (sisi == 0) {
      c.drawCircle(o, 9, p);
    } else {
      final putar = i % 5 == 1 ? pi / 4 : -pi / 2;
      c.drawPath(
          Path()
            ..addPolygon([
              for (var k = 0; k < sisi; k++)
                o + Offset.fromDirection(putar + k * 2 * pi / sisi, 11)
            ], true),
          p);
    }
    c.drawLine(o, o.translate(0, -17), p..strokeWidth = 2);
    c.drawCircle(o.translate(0, -18), 3, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final now = DateTime.now().toUtc(), t = anim.value;
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final k in sinyal) {
      final n = negaraSat[k];
      if (n == null) continue;
      final c = xy(n.$3, n.$4), w = warna(kunci.indexOf(k));
      for (var r = 0; r < 3; r++) {
        final f = (t + r / 3) % 1;
        canvas.drawCircle(
            c, 5 + f * 34, garis..color = w.withAlpha((255 * (1 - f)).round()));
      }
      canvas.drawCircle(c, 5, Paint()..color = w);
    }
    for (final s in sats) {
      final i = kunci.indexOf(s.pemilik);
      final p = s.posisi(now);
      final o = xy(p.$1.clamp(-60.0, 84.0), p.$2);
      final n = negaraSat[s.pemilik];
      if (n != null) {
        final c = xy(n.$3, n.$4);
        canvas.drawLine(o, c, garis..color = warna(i).withAlpha(70));
        canvas.drawCircle(
            Offset.lerp(o, c, t)!, 4, Paint()..color = warna(i));
      }
      ikon(canvas, o, i);
      teks(canvas, n == null ? s.pemilik : bendera(n.$1), o.translate(-14, 10));
    }
  }

  @override
  bool shouldRepaint(_SatPainter old) => true;
}
