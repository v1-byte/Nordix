import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'data.dart';

const _modes = [
  ('car', Icons.directions_car),
  ('bike', Icons.directions_bike),
  ('foot', Icons.directions_walk),
];

double _meters(LatLng a, LatLng b) => Geolocator.distanceBetween(
    a.latitude, a.longitude, b.latitude, b.longitude);

/// Jarak titik ke garis rute (pendekatan bidang datar, cukup untuk jarak dekat).
double _offRoute(LatLng p, List<LatLng> line) {
  final k = cos(p.latitude * pi / 180);
  var best = double.infinity;
  for (var i = 1; i < line.length; i++) {
    final ax = (line[i - 1].longitude - p.longitude) * k,
        ay = line[i - 1].latitude - p.latitude;
    final dx = (line[i].longitude - p.longitude) * k - ax,
        dy = line[i].latitude - p.latitude - ay;
    final len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (-(ax * dx + ay * dy) / len).clamp(0.0, 1.0);
    final x = ax + t * dx, y = ay + t * dy;
    best = min(best, x * x + y * y);
  }
  return sqrt(best) * 111320;
}

String _km(num m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';

String instruction(dynamic s) {
  final m = s['maneuver'];
  final String type = '${m['type']}', mod = '${m['modifier'] ?? ''}';
  final String name = '${s['name'] ?? ''}';
  final onto = name.isEmpty ? '' : ' onto $name';
  if (type == 'arrive') return 'Arrive at your destination';
  if (type == 'depart') return 'Head out${name.isEmpty ? '' : ' on $name'}';
  if (type.contains('roundabout') || type == 'rotary') {
    return 'At the roundabout, take exit ${m['exit'] ?? ''}$onto';
  }
  if (mod == 'uturn') return 'Make a U-turn$onto';
  if (mod.isEmpty || mod == 'straight') return 'Continue straight$onto';
  if (type == 'fork') return 'Keep $mod$onto';
  return 'Turn $mod$onto';
}

List<LatLng> _line(dynamic r) => [
      for (final c in r['geometry']['coordinates'])
        LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())
    ];

/// Rute, pilihan alternatif, cuaca saat tiba, dan navigasi langsung.
class Nav extends ChangeNotifier {
  Nav(this.say);
  final void Function(String) say;
  MapLibreMapController? map;

  String mode = 'car';
  List list = [];
  int chosen = 0, step = 1;
  LatLng? from, to;
  String weatherText = '';
  bool located = false, navigating = false, loading = false;

  StreamSubscription<Position>? _gps;
  int _seq = 0, _strikes = 0;
  double _nearest = double.infinity, toNext = 0;
  DateTime _lastReroute = DateTime(0);
  bool _dead = false;

  bool get active => list.isNotEmpty || loading;
  dynamic get route => list[chosen];
  List get steps => route['legs'][0]['steps'];

  void _changed() {
    if (!_dead) notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    _gps?.cancel();
    super.dispose();
  }

  Future<LatLng?> myPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        say('Turn on location (GPS) first.');
        return null;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p != LocationPermission.whileInUse &&
          p != LocationPermission.always) {
        say('Location permission is required.');
        return null;
      }
      located = true;
      _changed();
      final q = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 20)));
      return LatLng(q.latitude, q.longitude);
    } catch (_) {
      say('Could not get your location. Try again outdoors.');
      return null;
    }
  }

  Future<void> fromMe(LatLng dest) async {
    final me = await myPosition();
    if (me != null && !_dead) await start(me, dest);
  }

  Future<void> start(LatLng a, LatLng b, {bool fit = true}) async {
    from = a;
    to = b;
    final id = ++_seq;
    loading = true;
    _changed();
    try {
      final j = await routes(a, b, mode);
      if (_dead || id != _seq) return;
      list = j['routes'];
      chosen = 0;
      step = 1;
      _nearest = double.infinity;
      toNext = (steps.first['distance'] as num).toDouble();
      await _draw();
      if (fit) await _fit();
      _arrivalWeather(id);
    } catch (_) {
      if (id == _seq) say('No route found. Try a point close to a road.');
    } finally {
      if (id == _seq) {
        loading = false;
        _changed();
      }
    }
  }

  Future<void> setMode(String m) async {
    mode = m;
    if (from != null && to != null) await start(from!, to!);
  }

  Future<void> choose(int i) async {
    chosen = i;
    step = 1;
    _nearest = double.infinity;
    _changed();
    await _draw();
  }

  Future<void> _draw() async {
    await map?.clearLines();
    for (var i = 0; i < list.length; i++) {
      if (i == chosen) continue;
      await map?.addLine(LineOptions(
          geometry: _line(list[i]), lineColor: '#8899aa', lineWidth: 4));
    }
    await map?.addLine(LineOptions(
        geometry: _line(route), lineColor: '#ff8a2a', lineWidth: 6));
  }

  Future<void> _fit() async {
    final l = _line(route);
    await map?.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(
            southwest: LatLng(l.map((p) => p.latitude).reduce(min),
                l.map((p) => p.longitude).reduce(min)),
            northeast: LatLng(l.map((p) => p.latitude).reduce(max),
                l.map((p) => p.longitude).reduce(max))),
        left: 40, top: 90, right: 40, bottom: 220));
  }

  /// Perkiraan cuaca di tujuan pada jam tiba.
  Future<void> _arrivalWeather(int id) async {
    weatherText = '';
    try {
      final j = await getJson('api.open-meteo.com', '/v1/forecast', {
        'latitude': '${to!.latitude}',
        'longitude': '${to!.longitude}',
        'hourly': 'temperature_2m,precipitation_probability',
        'forecast_days': '7',
        'timezone': 'auto',
      });
      if (_dead || id != _seq) return;
      final t = DateTime.now().toUtc().add(Duration(
          seconds: (route['duration'] as num).toInt() +
              (j['utc_offset_seconds'] as num).toInt()));
      final key = t.toIso8601String().substring(0, 13);
      final i =
          (j['hourly']['time'] as List).indexWhere((x) => '$x'.startsWith(key));
      if (i < 0) return;
      weatherText =
          'At arrival: ${j['hourly']['temperature_2m'][i]}°C, rain chance ${j['hourly']['precipitation_probability'][i] ?? '-'}%';
      _changed();
    } catch (_) {/* rute tetap bisa dipakai */}
  }

  Future<void> go() async {
    final me = await myPosition();
    if (me == null || _dead || list.isEmpty) return;
    // Navigasi selalu dihitung dari posisi sekarang.
    if (_meters(me, from!) > 50) await start(me, to!, fit: false);
    if (_dead || list.isEmpty) return;
    navigating = true;
    _strikes = 0;
    _changed();
    await _gps?.cancel();
    _gps = Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.bestForNavigation,
                distanceFilter: 5))
        .listen(_onFix, onError: (_) => say('GPS signal lost.'));
    await _follow(me, null);
  }

  Future<void> _follow(LatLng p, double? heading) async {
    await map?.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(
        target: p, zoom: 17, tilt: 55, bearing: heading ?? 0)));
  }

  void _onFix(Position q) {
    if (_dead || !navigating || list.isEmpty) return;
    final me = LatLng(q.latitude, q.longitude);
    _follow(me, q.speed > 1 ? q.heading : null);
    if (_meters(me, to!) < 30) {
      say('You have arrived.');
      stop();
      return;
    }
    LatLng at(int i) {
      final c = steps[i]['maneuver']['location'];
      return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
    }

    final last = steps.length - 1;
    var i = min(step, last);
    var d = _meters(me, at(i));
    _nearest = min(_nearest, d);
    // Maju bila sudah sampai di belokan, atau sudah melewatinya.
    if (i < last && (d < 25 || (_nearest < 60 && d > _nearest + 40))) {
      step = ++i;
      d = _meters(me, at(i));
      _nearest = d;
    }
    toNext = d;

    _strikes = _offRoute(me, _line(route)) > max(60, q.accuracy * 2)
        ? _strikes + 1
        : 0;
    if (_strikes >= 3 &&
        DateTime.now().difference(_lastReroute).inSeconds > 15) {
      _strikes = 0;
      _lastReroute = DateTime.now();
      say('Off route. Recalculating...');
      start(me, to!, fit: false);
    }
    _changed();
  }

  void stop() {
    navigating = false;
    _gps?.cancel();
    _gps = null;
    _changed();
  }

  Future<void> clear() async {
    _seq++;
    stop();
    list = [];
    loading = false;
    weatherText = '';
    from = to = null;
    _changed();
    await map?.clearLines();
  }

  Widget _card(Widget child) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: const Color(0xee071226),
          border: Border.all(color: const Color(0xffff8a2a))),
      child: child);

  /// Petunjuk belokan berikutnya.
  Widget banner() {
    final i = min(step, steps.length - 1);
    return _card(Text('In ${_km(toNext)}: ${instruction(steps[i])}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)));
  }

  String _summary(dynamic r) {
    final s = (r['duration'] as num).toInt();
    final eta = DateTime.now().add(Duration(seconds: s));
    final h = s ~/ 3600, m = (s % 3600) ~/ 60;
    return '${h > 0 ? '$h h ' : ''}$m min · ${_km(r['distance'])} · arrive '
        '${'${eta.hour}'.padLeft(2, '0')}:${'${eta.minute}'.padLeft(2, '0')}';
  }

  void showSteps(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xf2071226),
      builder: (_) => ListView(children: [
            for (final (n, s) in steps.indexed)
              ListTile(
                  dense: true,
                  leading: Text('${n + 1}'),
                  title: Text(instruction(s)),
                  subtitle: Text(_km(s['distance']))),
          ]));

  Widget panel(BuildContext context) => _card(Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              for (final (m, icon) in _modes)
                IconButton(
                    onPressed: navigating ? null : () => setMode(m),
                    color: mode == m ? const Color(0xffff8a2a) : Colors.white70,
                    icon: Icon(icon)),
              const Spacer(),
              IconButton(onPressed: clear, icon: const Icon(Icons.close)),
            ]),
            if (loading) const LinearProgressIndicator(),
            if (list.isNotEmpty) ...[
              Text(_summary(route)),
              if (weatherText.isNotEmpty)
                Text(weatherText, style: const TextStyle(fontSize: 12)),
              Wrap(spacing: 6, children: [
                if (list.length > 1 && !navigating)
                  for (var i = 0; i < list.length; i++)
                    ChoiceChip(
                        label: Text('Route ${i + 1}'),
                        selected: i == chosen,
                        onSelected: (_) => choose(i)),
                FilledButton(
                    onPressed: navigating ? stop : go,
                    child: Text(navigating ? 'Stop' : 'Start')),
                TextButton(
                    onPressed: () => showSteps(context),
                    child: const Text('Steps')),
              ]),
            ],
          ]));
}
