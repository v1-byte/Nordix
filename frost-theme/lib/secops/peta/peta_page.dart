import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'data.dart';
import 'nav.dart';
import 'style.dart';

const cyan = Color(0xff39d5ff), pink = Color(0xffff5470), amber = Color(0xffff8a2a);
const cities = {
  'New York': LatLng(40.71, -74.0), 'São Paulo': LatLng(-23.55, -46.63),
  'London': LatLng(51.51, -0.13), 'Lagos': LatLng(6.52, 3.38),
  'Dubai': LatLng(25.2, 55.27), 'Makassar': LatLng(-5.14, 119.43),
  'Tokyo': LatLng(35.68, 139.69), 'Sydney': LatLng(-33.87, 151.21),
};

String two(int n) => '$n'.padLeft(2, '0');
String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
String date(DateTime t) =>
    '${['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'][t.weekday - 1]} '
    '${two(t.day)}/${two(t.month)}/${t.year}';
DateTime local(num offset) =>
    DateTime.now().toUtc().add(Duration(seconds: offset.toInt()));

String dateEn(DateTime t) =>
    '${['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][t.weekday - 1]} '
    '${two(t.day)}/${two(t.month)}/${t.year}';

String seasonEn(double lat, double? rain30) {
  if (lat.abs() < 23.5) {
    if (rain30 == null) return 'Tropical';
    final kind = rain30 >= 150 ? 'wet' : rain30 >= 60 ? 'transitional' : 'dry';
    return 'Likely $kind (${rain30.round()} mm in 30 days)';
  }
  var i = (DateTime.now().month % 12) ~/ 3;
  if (lat < 0) i = (i + 2) % 4;
  return ['Winter', 'Spring', 'Summer', 'Autumn'][i];
}

String utc(num s) {
  final m = s.abs() ~/ 60;
  return 'UTC${s < 0 ? '-' : '+'}${m ~/ 60}${m % 60 == 0 ? '' : ':${two(m % 60)}'}';
}

Widget box(Widget child, [Color c = cyan]) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
        color: const Color(0xdd071226), border: Border.all(color: c)),
    child: child);

/// Membangun ulang bagian kecil ini tiap detik, bukan seluruh peta.
Widget live(Widget Function() build) => StreamBuilder(
    stream: Stream.periodic(const Duration(seconds: 1)),
    builder: (_, snap) => build());

String? nameOf(Map m) {
  final n = '${m['name:latin'] ?? m['name'] ?? m['n'] ?? ''}';
  return n.isEmpty ? null : n;
}

/// Urutan objek: gunung, tempat, sungai/laut, permukiman, lainnya.
int rank(Map m) {
  if (m['ele'] != null) return 0;
  if (m['subclass'] != null) return 1;
  final i = ['river', 'stream', 'canal', 'lake', 'sea', 'ocean', 'bay',
    'hamlet', 'village', 'town', 'city'].indexOf('${m['class']}');
  return i < 0 ? 99 : i + 2;
}

class Spot {
  Spot(this.p, double zoom, {this.dalam = false, this.objek = const []})
      : a = address(p, zoom),
        w = weather(p) {
    a.ignore();
    w.ignore();
  }
  final LatLng p;
  final Future<dynamic> a, w;
  final bool dalam; // di dalam negara: detail di kanan atas
  final List<Map> objek; // yang tergambar di titik ketukan
}

class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.start, required this.startZoom, this.pickStart = false,
      this.embedded = false, this.lokasi = false, this.onDunia});
  final bool embedded, lokasi; // tetap di dalam kolom, tombol di bawah peta
  final VoidCallback? onDunia;
  final bool pickStart;
  final LatLng start;
  final double startZoom;
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  MapLibreMapController? map;
  Spot? spot;
  LatLng? origin;
  late final Nav nav = Nav(say);
  late double zoom = widget.startZoom;
  List offsets = [];
  Timer? refresh, wait;
  LatLng? seen;
  bool ready = false, busy = false, sat = true, tilted = false;
  String? info;
  String found = '';

  @override
  void initState() {
    super.initState();
    nav.addListener(() {
      if (mounted) setState(() {});
    });
    loadCities();
    refresh = Timer.periodic(const Duration(minutes: 15), (_) => loadCities());
  }

  @override
  void dispose() {
    refresh?.cancel();
    wait?.cancel();
    nav.dispose();
    super.dispose();
  }

  Future<void> loadCities() async {
    try {
      final j = await getJson('api.open-meteo.com', '/v1/forecast', {
        'latitude': cities.values.map((p) => p.latitude).join(','),
        'longitude': cities.values.map((p) => p.longitude).join(','),
        'current': 'temperature_2m,is_day',
        'timezone': 'auto',
      });
      if (mounted) setState(() => offsets = j);
    } catch (_) {/* dicoba lagi 15 menit kemudian */}
  }

  void say(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(s, maxLines: 4, overflow: TextOverflow.ellipsis)));
  }

  Offset? titik; // posisi layar titik terpilih

  double get skala => defaultTargetPlatform == TargetPlatform.android
      ? MediaQuery.devicePixelRatioOf(context)
      : 1.0;

  Future<List<Map>> objects(Point<double> t) async {
    try {
      final f = await map!.queryRenderedFeaturesInRect(
          Rect.fromCircle(center: Offset(t.x, t.y), radius: 24 * skala),
          <String>[],
          null);
      return [
        for (final x in f)
          if (x['properties'] is Map) x['properties'] as Map
      ]..sort((a, b) => rank(a).compareTo(rank(b)));
    } catch (_) {
      return [];
    }
  }

  Future<void> follow() async {
    final s = spot;
    if (s == null || !s.dalam) return;
    final q = await map!.toScreenLocation(s.p);
    if (!mounted || spot != s) return;
    setState(() => titik = Offset(q.x / skala, q.y / skala));
  }

  final kotak = GlobalKey(); // ukuran gambar peta

  Future<void> myLoc() async {
    final me = await nav.myPosition();
    if (me != null) {
      await map?.animateCamera(CameraUpdate.newLatLngZoom(me, 16));
    }
  }

  void putar(double d) => map?.animateCamera(CameraUpdate.bearingTo(
      (map?.cameraPosition?.bearing ?? 0) + d));

  Widget bingkai(List<Widget> isi) {
    final tumpuk = Stack(key: kotak, fit: StackFit.expand, children: isi);
    if (!widget.embedded) {
      return Scaffold(resizeToAvoidBottomInset: false, body: tumpuk);
    }
    Widget t(IconData i, String label, VoidCallback f) => TextButton.icon(
        onPressed: f, icon: Icon(i, size: 18), label: Text(label));
    return Material(
        color: const Color(0xff050b18),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRect(
                      child: MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          removeBottom: true,
                          removeLeft: true,
                          removeRight: true,
                          child: tumpuk))),
              Wrap(alignment: WrapAlignment.center, children: [
                t(Icons.add, 'Perbesar',
                    () => map?.animateCamera(CameraUpdate.zoomIn())),
                t(Icons.remove, 'Perkecil',
                    () => map?.animateCamera(CameraUpdate.zoomOut())),
                t(Icons.public, 'Dunia', () => widget.onDunia?.call()),
                t(Icons.my_location, 'Lokasiku', myLoc),
                t(Icons.explore, 'Utara',
                    () => map?.animateCamera(CameraUpdate.bearingTo(0))),
                t(Icons.rotate_left, 'Putar kiri', () => putar(-45)),
                t(Icons.rotate_right, 'Putar kanan', () => putar(45)),
                t(Icons.threed_rotation, '3D', tilt),
                t(Icons.satellite_alt, 'Satelit', toggleSat),
              ]),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: TextField(
                      onSubmitted: find,
                      decoration: const InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Cari negara, kota, desa, jalan'))),
              if (nav.navigating && nav.list.isNotEmpty) nav.banner(),
              if (nav.active) nav.panel(context),
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                      '${info ?? ''}\n© OpenStreetMap, OpenFreeMap, Open-Meteo, Wikidata, Wikipedia, Marine Regions, GEBCO, Mapzen, Esri, Maxar',
                      style: const TextStyle(fontSize: 10, color: cyan))),
            ]));
  }

  Future<void> pick(LatLng p, [double? z, Point<double>? ketuk]) async {
    // Dari jauh terbang mendekat; di level jalan, miring jadi 3D.
    // Dari peta dunia tetap di tingkat negara; selain itu terbang mendekat.
    final goal = z ?? (zoom < 5 ? zoom : zoom < 8 ? 11.0 : max(zoom, 16.5));
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.click);
    final objek = ketuk == null ? <Map>[] : await objects(ketuk);
    if (!mounted) return;
    titik = null;
    final s = Spot(p, goal < 5 ? 3.0 : goal >= 15 ? 18.0 : goal,
        dalam: goal >= 5, objek: objek);
    setState(() => spot = s);
    await map?.clearCircles();
    await map?.addCircle(CircleOptions(
        geometry: p, circleRadius: 8, circleColor: '#ff5470',
        circleStrokeColor: '#ffffff', circleStrokeWidth: 2));
    final ring = await map?.addCircle(CircleOptions(
        geometry: p, circleRadius: 60, circleOpacity: 0,
        circleStrokeColor: '#39d5ff', circleStrokeWidth: 3));
    if (!mounted || ring == null) return;
    // Titik jatuh tepat di bawah bulatan pertama.
    final size = kotak.currentContext?.size ?? MediaQuery.sizeOf(context);
    final deg = 360 / (512 * pow(2, goal));
    map?.animateCamera(
        CameraUpdate.newCameraPosition(CameraPosition(
            target: LatLng(
                (p.latitude -
                        size.height * (.5 - Garis.ay) * deg *
                            cos(p.latitude * pi / 180))
                    .clamp(-80.0, 80.0),
                p.longitude + size.width * (.5 - Garis.ax) * deg),
            zoom: goal,
            tilt: goal >= 15 ? 55 : 0)),
        duration: const Duration(milliseconds: 2200));
    // Cincin "target lock" mengecil ke titik.
    for (var r = 58.0; r >= 14; r -= 2) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (!mounted || spot != s) return;
      await map?.updateCircle(ring, CircleOptions(circleRadius: r));
    }
  }

  void close() {
    map?.clearCircles();
    setState(() => spot = null);
  }

  Widget details(Spot s) => Detail(s,
          key: ObjectKey(s),
          titik: titik,
          onClose: close,
          onStart: () {
            origin = s.p;
            say('Start point saved. Pick a destination.');
          },
          onRoute: origin == null ? null : () => goFrom(origin, s.p),
          onFromMe: () => goFrom(null, s.p));

  /// Rute dari titik awal tersimpan, atau dari lokasi perangkat bila null.
  void goFrom(LatLng? a, LatLng b) {
    close();
    a == null ? nav.fromMe(b) : nav.start(a, b);
  }

  Future<void> find(String q) async {
    try {
      final List r = await search(q);
      if (r.isEmpty) return say('"$q" was not found');
      final p = LatLng(double.parse(r[0]['lat']), double.parse(r[0]['lon']));
      // Negara, provinsi, kota, desa, lalu jalan.
      final num k = r[0]['place_rank'] ?? 26;
      final z = k <= 4 ? 4.0 : k <= 10 ? 7.0 : k <= 16 ? 11.0 : k <= 20 ? 14.0 : 16.0;
      await map?.animateCamera(CameraUpdate.newCameraPosition(
          CameraPosition(target: p, zoom: z, tilt: z >= 14 ? 55 : 0)));
      await pick(p, z);
    } catch (_) {
      say('Search failed. Check your internet connection.');
    }
  }

  void toggleSat() {
    sat = !sat;
    map?.setLayerVisibility('sat', sat);
  }

  /// Lapisan objek kecil yang muncul mulai zoom 16.
  Future<void> addDetailLayers() async {
    final m = map!;
    const color = ['get', 'c'];
    await m.addGeoJsonSource(
        'osm', {'type': 'FeatureCollection', 'features': []});
    await m.addLineLayer(
        'osm',
        'osm-line',
        LineLayerProperties(
            lineColor: color, lineWidth: 1.5, lineDasharray: [2, 1]),
        minzoom: 16,
        enableInteraction: false);
    await m.addCircleLayer('osm', 'osm-dot',
        CircleLayerProperties(circleColor: color, circleRadius: 3),
        minzoom: 16,
        filter: ['==', ['geometry-type'], 'Point'],
        enableInteraction: false);
    await m.addSymbolLayer(
        'osm',
        'osm-name',
        SymbolLayerProperties(
            textField: ['get', 'n'],
            textFont: ['Noto Sans Regular'],
            textSize: 10,
            textColor: color,
            textHaloColor: '#050b18',
            textHaloWidth: 1.2,
            textOffset: [0, 1]),
        minzoom: 17,
        enableInteraction: false);
    ready = true;
    seen = null;
    await survey();
  }

  /// Keterangan sesuai tingkat zoom, plus objek kecil saat sangat dekat.
  Future<void> survey() async {
    final c = map?.cameraPosition?.target;
    if (c == null || !mounted) return;
    final (level, n) = zoom < 5
        ? ('COUNTRY', 3.0)
        : zoom < 8
            ? ('PROVINCE', 5.0)
            : zoom < 11
                ? ('CITY/REGENCY', 10.0)
                : zoom < 14
                    ? ('DISTRICT/VILLAGE', 14.0)
                    : ('STREET/ALLEY', 18.0);
    final km = (context.size?.width ?? MediaQuery.sizeOf(context).width) *
        78.2715 *
        cos(c.latitude * pi / 180) /
        pow(2, zoom);
    try {
      final j = await address(c, n);
      if (mounted) {
        setState(() => info =
            '$level: ${j['display_name'] ?? 'water / unnamed'}\n'
            'Screen width ≈ ${km < 1 ? '${(km * 1000).round()} m' : '${km.round()} km'}');
      }
    } catch (_) {/* dicoba lagi saat peta digeser */}
    await loadDetail(c);
  }

  Future<void> loadDetail(LatLng c) async {
    final s = seen;
    if (!ready || busy || zoom < 16) return;
    if (s != null &&
        (s.latitude - c.latitude).abs() < .002 &&
        (s.longitude - c.longitude).abs() < .002) {
      return;
    }
    busy = true;
    try {
      final (data, summary) = await osmDetail(c);
      await map?.setGeoJsonSource('osm', data);
      seen = c;
      if (mounted) setState(() => found = summary);
    } catch (_) {
      if (mounted) {
        setState(() => found = 'Small objects failed to load, pan to retry');
      }
    }
    busy = false;
  }

  void tilt() {
    final c = map?.cameraPosition;
    if (c == null) return;
    map!.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(
        target: c.target,
        zoom: c.zoom,
        bearing: c.bearing,
        tilt: c.tilt > 10 ? 0 : 60)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: spot == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: bingkai([
        MapLibreMap(
          styleString: intelStyle,
          // Geseran di atas peta menggerakkan peta, bukan menggulir halaman.
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          initialCameraPosition: CameraPosition(
              target: widget.start,
              zoom: widget.pickStart ? 2 : widget.startZoom,
              tilt: !widget.pickStart && widget.startZoom >= 15 ? 55 : 0),
          trackCameraPosition: true,
          myLocationEnabled: nav.located,
          onMapCreated: (c) {
            map = c;
            nav.map = c;
          },
          onStyleLoadedCallback: () {
            addDetailLayers();
            if (widget.lokasi) myLoc();
            if (widget.pickStart) {
              pick(widget.start, widget.startZoom < 8 ? 11 : 17);
            }
          },
          onCameraIdle: () {
            follow();
            wait?.cancel();
            if (!nav.navigating) {
              wait = Timer(const Duration(milliseconds: 1200), survey);
            }
            setState(() => zoom = map?.cameraPosition?.zoom ?? zoom);
            // Miringkan sekali tiap kali masuk zoom dekat agar gedung 3D terlihat.
            if (zoom >= 15 && !tilted) {
              tilted = true;
              if ((map?.cameraPosition?.tilt ?? 0) < 10) tilt();
            } else if (zoom < 14) {
              tilted = false;
            }
          },
          onMapClick: (Point<double> t, LatLng p) {
            if (!nav.navigating) pick(p, null, t);
          },
        ),
        if (!widget.embedded) SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              if (nav.navigating && nav.list.isNotEmpty) nav.banner(),
              if (!nav.active && spot == null) live(() {
                final u = DateTime.now().toUtc();
                return box(Text(
                    '${dateEn(u)}   ${clock(u)} UTC\n'
                    'North: ${seasonEn(45, null)} | South: ${seasonEn(-45, null)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: cyan, fontWeight: FontWeight.bold)));
              }),
              const SizedBox(height: 6),
              if (!nav.navigating && spot == null) box(TextField(
                  onSubmitted: find,
                  decoration: const InputDecoration.collapsed(
                      hintText: 'Search country, city, village, street'))),
              if (info != null && !nav.active && spot == null)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: box(Text(
                        '$info${zoom >= 16 && found.isNotEmpty ? '\n$found' : ''}',
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11)))),
              const Spacer(),
              // Satu baris tombol agar tetap muat saat layar mendatar.
              Row(spacing: 8, children: [
                FloatingActionButton.small(
                    heroTag: null,
                    onPressed: () => Navigator.maybePop(context),
                    child: const Icon(Icons.arrow_back)),
                const Spacer(),
                FloatingActionButton.small(
                    heroTag: null,
                    onPressed: () async {
                      final me = await nav.myPosition();
                      if (me != null) {
                        await map?.animateCamera(
                            CameraUpdate.newLatLngZoom(me, 16));
                      }
                    },
                    child: const Icon(Icons.my_location)),
                if (zoom >= 13)
                  FloatingActionButton.small(
                      heroTag: null, onPressed: tilt, child: const Text('3D')),
                FloatingActionButton.small(
                    heroTag: null,
                    onPressed: toggleSat,
                    child: const Text('SAT')),
              ]),
              if (zoom < 5 && !nav.active && offsets.length == cities.length)
                SizedBox(
                  height: 92,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final (i, e) in cities.entries.indexed)
                      GestureDetector(
                        onTap: () => map?.animateCamera(
                            CameraUpdate.newLatLngZoom(e.value, 11)),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: live(() => box(
                              Text(
                                  '${e.key}\n${clock(local(offsets[i]['utc_offset_seconds']))}\n'
                                  '${offsets[i]['current']['is_day'] == 1 ? 'Day' : 'Night'}  '
                                  '${offsets[i]['current']['temperature_2m']}°C'),
                              pink)),
                        ),
                      )
                  ]),
                ),
              if (nav.active) nav.panel(context),
              const SizedBox(height: 8),
              Text(
                  'Zoom ${zoom.toStringAsFixed(1)}'
                  '${zoom >= 14 ? ' | Buildings: blue low, red tall' : ''}\n'
                  '© OpenStreetMap, OpenFreeMap, Open-Meteo, Wikidata, GEBCO, Mapzen, Esri, Maxar',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10, color: cyan)),
            ]),
          ),
        ),
        if (spot != null && !nav.navigating)
          Positioned.fill(child: details(spot!)),
      ]));
  }
}

class Detail extends StatefulWidget {
  const Detail(this.s,
      {super.key,
      required this.onStart,
      required this.onFromMe,
      required this.onClose,
      this.onRoute,
      this.titik});
  final Offset? titik;
  final Spot s;
  final VoidCallback onStart, onFromMe, onClose;
  final VoidCallback? onRoute;
  @override
  State<Detail> createState() => _DetailState();
}

class _DetailState extends State<Detail> {
  late final c =
      widget.s.a.then((j) => country(j['address']?['country_code']));
  late final n = nearby(widget.s.p);
  late final g = relief(widget.s.p);
  late final q = discharge(widget.s.p);
  late final pics = photos(widget.s.p);
  late final wk = wiki(widget.s.p);
  late final nama = judul();

  Future<String> judul() async {
    if (widget.s.dalam) {
      for (final m in widget.s.objek) {
        final n = nameOf(m);
        if (n != null) return n;
      }
    }
    final j = await widget.s.a;
    final Map ad = j['address'] ?? {};
    if (!widget.s.dalam && ad['country'] != null) return '${ad['country']}';
    final n = '${j['name'] ?? ''}';
    if (n.isNotEmpty) return n;
    for (final k in ['village', 'hamlet', 'suburb', 'town', 'city', 'county',
      'state', 'country']) {
      if (ad[k] != null) return '${ad[k]}';
    }
    return await sea(widget.s.p) ?? 'Tanpa nama';
  }

  String objekTeks() {
    final hasil = <String>{};
    for (final m in widget.s.objek) {
      final n = nameOf(m);
      final baris = [
        if (n != null) '■ $n',
        for (final e in m.entries)
          if (!'${e.key}'.startsWith('name') && e.key != 'n' && '${e.value}'.isNotEmpty)
            '${words(e.key)}: ${e.value}'
      ];
      if (baris.isNotEmpty) hasil.add(baris.join('\n'));
    }
    return hasil.isEmpty ? 'Tidak ada objek peta di titik ini.' : hasil.take(8).join('\n\n');
  }

  static const tinta = Color(0xff2b2235);
  String? besar; // judul detail yang sedang diperbesar

  /// Satu detail tanpa kotak: kecil tapi utuh, ketuk untuk memperbesar.
  Widget catatan(String title, Widget Function(bool big) body) {
    if (besar != null && besar != title) return const SizedBox.shrink();
    final big = besar == title;
    return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: big ? null : () => setState(() => besar = title),
        child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: big ? 18 : 11, height: 1.35),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(
                                title[0] + title.substring(1).toLowerCase(),
                                style: TextStyle(
                                    fontSize: big ? 24 : 14,
                                    fontWeight: FontWeight.bold,
                                    decoration: TextDecoration.underline))),
                        if (big)
                          TextButton(
                              onPressed: () => setState(() => besar = null),
                              child: const Text('_',
                                  style: TextStyle(
                                      color: tinta,
                                      fontSize: 30,
                                      fontFamily: 'Tulisan'))),
                      ]),
                      body(big),
                    ]))));
  }

  Widget gallery() => FutureBuilder(
      future: pics,
      builder: (_, r) => catatan(
          'PHOTOS',
          (big) => r.hasError
              ? const Text('Photos are currently unavailable.')
              : !r.hasData
                  ? const Text('Loading...')
                  : r.data!.isEmpty
                      ? const Text('No photos found near this point.')
                      : Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final x in r.data!)
                            SizedBox(
                                width: big ? 260 : 70,
                                child: Column(children: [
                                  Image.network(x.url,
                                      headers: agent,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.broken_image)),
                                  Text(x.credit,
                                      style: TextStyle(fontSize: big ? 12 : 7)),
                                ])),
                        ])));

  Widget section<T>(String title, Future<T> f, String Function(T) text) =>
      FutureBuilder<T>(
          future: f,
          builder: (_, s) => live(() {
                final isi = s.hasError
                    ? 'This data is currently unavailable.'
                    : s.hasData
                        ? text(s.data as T)
                        : 'Loading...';
                return catatan(
                    title, (big) => big ? SelectableText(isi) : Text(isi));
              }));

  /// Derajat, menit, detik.
  String dms(double v, String pos, String neg) {
    final a = v.abs(), deg = a.floor();
    final m = ((a - deg) * 60).floor();
    final sec = (a - deg - m / 60) * 3600;
    return '$deg° $m\' ${sec.toStringAsFixed(1)}" ${v >= 0 ? pos : neg}';
  }

  String words(Object? k) => '$k'.replaceAll('_', ' ').replaceAll(':', ' ');

  Widget tautan(String label, VoidCallback aksi) => GestureDetector(
      onTap: () {
        widget.onClose();
        aksi();
      },
      child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text('- $label',
              style: const TextStyle(
                  fontSize: 12, decoration: TextDecoration.underline))));

  /// Nama, garis penunjuk, lalu detail, seperti sketsa pena. Di dalam
  /// negara, peta tetap terlihat dan detail ada di kanan atas.
  Widget kertas(List<Widget> bagian) {
    const warna = Color(0xffe6d0da);
    const pudar = BoxDecoration(color: Color(0xeee6d0da), boxShadow: [
      BoxShadow(color: Color(0xeee6d0da), blurRadius: 14, spreadRadius: 2)
    ]);
    final diPeta = widget.s.dalam && besar == null;
    return Material(
        type: diPeta ? MaterialType.transparency : MaterialType.canvas,
        color: diPeta ? null : const Color(0xf0e6d0da),
        child: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'Tulisan', color: tinta),
            child: LayoutBuilder(builder: (_, k) {
              final w = k.maxWidth, h = k.maxHeight;
              final kecil = besar == null;
              final lapang = diPeta && h > 420;
              final sisa = lapang ? h * .36 : 6.0;
              final t = (diPeta ? widget.titik : null) ??
                  Offset(w * Garis.ax, h * Garis.ay);
              // Garis disembunyikan bila peta digeser jauh dari titik.
              final pas = t.dx > w * .2 && t.dx < w * .43 &&
                  t.dy > h * .22 && t.dy < h * .85;
              final a = pas ? t : Offset(w * Garis.ax, h * Garis.ay);
              return Stack(children: [
                if (diPeta)
                  Positioned(
                      left: w * .53,
                      right: 0,
                      top: h * Garis.by - 24,
                      bottom: sisa,
                      child: const DecoratedBox(decoration: pudar)),
                if (kecil) ...[
                  Positioned.fill(
                      child: CustomPaint(
                          painter: Garis(pas ? a : null, lapang ? .64 : .93))),
                  Positioned(
                      left: 8,
                      right: w - a.dx + 14,
                      bottom: h - a.dy - 14,
                      child: Align(
                          alignment: Alignment.bottomRight,
                          child: DecoratedBox(
                              decoration: diPeta ? pudar : const BoxDecoration(),
                              child: FutureBuilder<String>(
                                  future: nama,
                                  builder: (_, r) => Text(
                                      r.hasError
                                          ? 'Data tidak tersedia'
                                          : r.data ?? '...',
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                          fontSize: 20,
                                          height: 1.2,
                                          decoration:
                                              TextDecoration.underline)))))),
                ],
                Positioned(
                    left: kecil ? w * .55 : 20,
                    right: 8,
                    top: kecil
                        ? h * Garis.by - 20
                        : MediaQuery.paddingOf(context).top + 48,
                    bottom: sisa,
                    child: ListView(padding: EdgeInsets.zero, children: [
                      if (kecil)
                        const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text('Detail',
                                style: TextStyle(
                                    fontSize: 22,
                                    decoration: TextDecoration.underline))),
                      ...bagian,
                      if (kecil) ...[
                        tautan('Route from my location', widget.onFromMe),
                        tautan('Set as start point', widget.onStart),
                        if (widget.onRoute != null)
                          tautan('Route from start point', widget.onRoute!),
                      ],
                    ])),
                Positioned(
                    left: 4,
                    top: MediaQuery.paddingOf(context).top,
                    child: IconButton(
                        onPressed: widget.onClose,
                        style: IconButton.styleFrom(backgroundColor: warna),
                        icon: const Icon(Icons.close, color: tinta))),
              ]);
            })));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.s.p;
    final bagian = <Widget>[
            catatan('OBJECT', (big) => Text(objekTeks())),
            section('WIKIPEDIA', wk, (String t) => t),
            gallery(),
            section('PLACE', widget.s.a, (dynamic j) => [
                  'Name: ${'${j['name'] ?? ''}'.isEmpty ? 'not recorded' : j['name']}',
                  'Type: ${placeType(j)}',
                  'Category: ${words(j['category'] ?? 'not recorded')}',
                  'Full address: ${j['display_name'] ?? 'no address (open water or unmapped area)'}',
                  'OpenStreetMap object: ${j['osm_type'] ?? '-'} ${j['osm_id'] ?? ''}',
                ].join('\n')),
            section('ADDRESS BREAKDOWN', widget.s.a, (dynamic j) {
              final Map ad = j['address'] ?? {};
              final lines = [
                for (final e in ad.entries)
                  if (!'${e.key}'.startsWith('ISO'))
                    '${words(e.key)}: ${e.value}'
              ];
              return lines.isEmpty ? 'Not recorded' : lines.join('\n');
            }),
            section('EXTRA INFORMATION', widget.s.a, (dynamic j) {
              final Map x = j['extratags'] ?? {};
              return x.isEmpty
                  ? 'No extra details are recorded for this object.'
                  : x.entries
                      .map((e) => '${words(e.key)}: ${e.value}')
                      .join('\n');
            }),
            section('COORDINATES', Future.value(p), (LatLng l) =>
                'Decimal: ${l.latitude.toStringAsFixed(6)}, ${l.longitude.toStringAsFixed(6)}\n'
                'DMS: ${dms(l.latitude, 'N', 'S')}, ${dms(l.longitude, 'E', 'W')}'),
            section('LOCAL TIME AND WEATHER', widget.s.w, (dynamic j) {
              final c = j['current'], d = j['daily'];
              final t = local(j['utc_offset_seconds']);
              final rain = (d['precipitation_sum'] as List)
                  .whereType<num>()
                  .fold<double>(0, (s, v) => s + v);
              String time(String k) => '${d[k].last}'.split('T').last;
              return '${dateEn(t)}  ${clock(t)}\n'
                  'Time zone: ${j['timezone']} (${utc(j['utc_offset_seconds'])})\n'
                  'Daylight: ${c['is_day'] == 1 ? 'day' : 'night'}\n'
                  'Season: ${seasonEn(p.latitude, rain)}\n'
                  'Temperature: ${c['temperature_2m']}°C (feels like ${c['apparent_temperature']}°C)\n'
                  'Today: low ${d['temperature_2m_min'].last}°C, high ${d['temperature_2m_max'].last}°C\n'
                  'Humidity: ${c['relative_humidity_2m']}%\n'
                  'Cloud cover: ${c['cloud_cover']}%\n'
                  'Precipitation now: ${c['precipitation']} mm\n'
                  'Wind: ${c['wind_speed_10m']} km/h from ${c['wind_direction_10m']}°, gusts ${c['wind_gusts_10m']} km/h\n'
                  'Surface pressure: ${c['surface_pressure']} hPa\n'
                  'Maximum UV index today: ${d['uv_index_max'].last}\n'
                  'Sunrise ${time('sunrise')}, sunset ${time('sunset')}\n'
                  'Elevation: ${j['elevation']} m';
            }),
            section('NEARBY', n, (Map<String, Set<String>> m) => m.entries.map((e) {
                  final l = e.value.toList()
                    ..sort((x, y) => (x.startsWith('(') ? 1 : 0)
                        .compareTo(y.startsWith('(') ? 1 : 0));
                  return '■ ${e.key}\n'
                      '${l.isEmpty ? 'nothing recorded' : l.take(25).join('\n')}';
                }).join('\n\n')),
            section('TERRAIN', g, (String t) => t),
            section('RIVER FLOW', q, (String t) => t),
            section('COUNTRY', c, (String t) => t),
    ];
    return kertas(bagian);
  }
}

/// Dua bulatan, garis patah, dan garis tegak pemisah.
class Garis extends CustomPainter {
  Garis(this.a, this.akhir);
  final Offset? a;
  final double akhir;
  static const ax = .40, ay = .44, bx = .49, by = .16;

  @override
  void paint(Canvas canvas, Size s) {
    final pena = Paint()
      ..color = _DetailState.tinta
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    // Tepi terang agar tinta terbaca di atas peta gelap.
    final tepi = Paint()
      ..color = const Color(0xffe6d0da)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final isi = Paint()..color = _DetailState.tinta;
    final latar = Paint()..color = const Color(0xffe6d0da);
    final b = Offset(s.width * bx, s.height * by);
    final jalur = Path()
      ..moveTo(s.width * .525, b.dy - 6)
      ..quadraticBezierTo(
          s.width * .535, s.height * .4, s.width * .53, s.height * akhir);
    final awal = a;
    if (awal != null) {
      jalur
        ..moveTo(awal.dx + 13, awal.dy)
        ..lineTo(awal.dx + s.width * .05, awal.dy - 3)
        ..lineTo(b.dx - 3, b.dy + 18);
    }
    canvas.drawPath(jalur, tepi);
    canvas.drawPath(jalur, pena);
    for (final t in [if (awal != null) awal, b]) {
      canvas.drawCircle(t, 11, latar);
      canvas.drawCircle(t, 6, isi);
      canvas.drawCircle(t.translate(1, -.5), 8, pena);
    }
  }

  @override
  bool shouldRepaint(Garis old) => old.a != a || old.akhir != akhir;

  @override
  bool hitTest(Offset position) => false;
}
