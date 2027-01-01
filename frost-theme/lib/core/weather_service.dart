import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'local_store.dart';

class WeatherState {
  const WeatherState({this.city, this.temp, this.max, this.min, this.code, this.error, this.loading = false});

  final String? city;
  final double? temp, max, min;
  final int? code;
  final String? error;
  final bool loading;
}

/// Cuaca dari Open-Meteo (tanpa kunci API). Pengguna memilih kota lewat nama;
/// koordinat dicari lewat geocoding Open-Meteo. Butuh internet.
class WeatherService {
  WeatherService._();
  static final WeatherService instance = WeatherService._();

  final ValueNotifier<WeatherState> state = ValueNotifier(const WeatherState());
  bool _started = false;
  Timer? _timer;
  double? _lat, _lon;
  String? _city;

  Future<void> ensureLoaded() async {
    if (_started) return;
    _started = true;
    final raw = await LocalStore.readString('weather_place');
    if (raw != null) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        _city = m['city'] as String?;
        _lat = (m['lat'] as num?)?.toDouble();
        _lon = (m['lon'] as num?)?.toDouble();
      } catch (_) {}
    }
    if (_lat != null && _lon != null) await refresh();
    _timer = Timer.periodic(const Duration(minutes: 30), (_) => refresh());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> setCity(String name) async {
    final q = name.trim();
    if (q.isEmpty) return;
    state.value = WeatherState(city: q, loading: true);
    try {
      final g = await _getJson(Uri.https('geocoding-api.open-meteo.com', '/v1/search',
          {'name': q, 'count': '1', 'language': 'id', 'format': 'json'}));
      final results = g['results'] as List?;
      if (results == null || results.isEmpty) {
        state.value = WeatherState(city: q, error: 'Kota tidak ditemukan');
        return;
      }
      final r = results.first as Map<String, dynamic>;
      _lat = (r['latitude'] as num).toDouble();
      _lon = (r['longitude'] as num).toDouble();
      _city = (r['name'] as String?) ?? q;
      await LocalStore.writeString(
          'weather_place', jsonEncode({'city': _city, 'lat': _lat, 'lon': _lon}));
      await refresh();
    } catch (_) {
      state.value = WeatherState(city: q, error: 'Gagal memuat. Periksa internet.');
    }
  }

  Future<void> refresh() async {
    if (_lat == null || _lon == null) return;
    final prev = state.value;
    state.value = WeatherState(
        city: _city, temp: prev.temp, max: prev.max, min: prev.min, code: prev.code, loading: true);
    try {
      final f = await _getJson(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '$_lat',
        'longitude': '$_lon',
        'current': 'temperature_2m,weather_code',
        'daily': 'temperature_2m_max,temperature_2m_min',
        'timezone': 'auto',
        'forecast_days': '1',
      }));
      final cur = f['current'] as Map<String, dynamic>;
      final daily = f['daily'] as Map<String, dynamic>;
      state.value = WeatherState(
        city: _city,
        temp: (cur['temperature_2m'] as num).toDouble(),
        code: (cur['weather_code'] as num).toInt(),
        max: ((daily['temperature_2m_max'] as List).first as num).toDouble(),
        min: ((daily['temperature_2m_min'] as List).first as num).toDouble(),
      );
    } catch (_) {
      state.value = WeatherState(city: _city, error: 'Gagal memuat. Periksa internet.');
    }
  }

  Future<Map<String, dynamic>> _getJson(Uri u) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final r = await (await c.getUrl(u)).close();
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      final body = await r.transform(utf8.decoder).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      c.close();
    }
  }
}
