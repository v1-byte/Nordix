import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'native.dart';

// ───────────────────────── Jam ─────────────────────────

final clock = ValueNotifier<DateTime>(DateTime.now());
Timer? _tick;

void startClock() {
  _tick?.cancel();
  void schedule() {
    final now = DateTime.now();
    clock.value = now;
    _tick = Timer(Duration(milliseconds: 1000 - now.millisecond), schedule);
  }

  schedule();
}

void stopClock() {
  _tick?.cancel();
  _tick = null;
}

// ───────────────────────── Baterai ─────────────────────────

class BatteryInfo {
  const BatteryInfo(this.level, this.charging);
  final int level;
  final bool charging;

  @override
  bool operator ==(Object other) =>
      other is BatteryInfo && other.level == level && other.charging == charging;

  @override
  int get hashCode => Object.hash(level, charging);
}

final battery = ValueNotifier<BatteryInfo>(const BatteryInfo(100, false));

final stats = ValueNotifier<Map<Object?, Object?>?>(null);

double usedRatio(String key) {
  final s = stats.value;
  if (s == null) return 0;
  return 1 - (s['${key}Free'] as int) / (s['${key}Total'] as int);
}

String diskFree() {
  final free = stats.value?['diskFree'] as int?;
  return free == null ? '...' : '${(free / 1e9).toStringAsFixed(1)} GB kosong';
}

Future<void> refreshBattery() async {
  stats.value = await Native.stats();
  final map = await Native.battery();
  if (map == null) return;
  battery.value = BatteryInfo(map['level'] as int, map['charging'] as bool);
}

// ───────────────────────── Pengaturan ─────────────────────────

class AppSettings extends ChangeNotifier {
  String name = 'Pengguna';
  DateTime birth = DateTime(1999, 10, 20);
  String city = 'Makassar';
  double lat = -5.1477;
  double lon = 119.4327;
  String quote = "Don't give up your dream just because there is no applause.";
  int theme = 0;
  int ledColor = 0;
  int water = 0;
  String waterDay = '';
  Map<String, String> shortcuts = {};

  Future<void> load() async {
    final raw = await Native.load();
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      name = j['name'] as String? ?? name;
      birth = DateTime.tryParse(j['birth'] as String? ?? '') ?? birth;
      city = j['city'] as String? ?? city;
      lat = (j['lat'] as num?)?.toDouble() ?? lat;
      lon = (j['lon'] as num?)?.toDouble() ?? lon;
      quote = j['quote'] as String? ?? quote;
      theme = j['theme'] as int? ?? theme;
      ledColor = j['ledColor'] as int? ?? ledColor;
      water = j['water'] as int? ?? water;
      waterDay = j['waterDay'] as String? ?? waterDay;
      shortcuts = Map<String, String>.from(j['shortcuts'] as Map? ?? {});
    } catch (_) {
      // Data rusak: pakai nilai bawaan.
    }
  }

  /// Ubah nilai lalu simpan.
  void update(void Function() change) {
    change();
    notifyListeners();
    Native.save(jsonEncode({
      'name': name,
      'birth': birth.toIso8601String(),
      'city': city,
      'lat': lat,
      'lon': lon,
      'quote': quote,
      'theme': theme,
      'ledColor': ledColor,
      'water': water,
      'waterDay': waterDay,
      'shortcuts': shortcuts,
    }));
  }

  /// Hitungan air minum kembali ke nol setiap hari baru.
  void rollWaterDay() {
    final today = ymd(DateTime.now());
    if (waterDay != today) {
      update(() {
        waterDay = today;
        water = 0;
      });
    }
  }
}

final settings = AppSettings();

// ───────────────────────── Cuaca (Open-Meteo, tanpa API key) ─────────────────────────

class Weather {
  const Weather(this.temp, this.code);
  final double temp;
  final int code;

  String get label {
    if (code <= 1) return 'Sunny';
    if (code <= 3) return 'Cloudy';
    if (code <= 48) return 'Fog';
    if (code >= 95) return 'Storm';
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) return 'Snow';
    return 'Rain';
  }
}

final weather = ValueNotifier<Weather?>(null);
DateTime? _weatherAt;

Future<Map<String, dynamic>?> _getJson(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join();
    return jsonDecode(body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<void> refreshWeather({bool force = false}) async {
  final last = _weatherAt;
  if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 30)) {
    return;
  }
  final json = await _getJson(Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '${settings.lat}',
    'longitude': '${settings.lon}',
    'current': 'temperature_2m,weather_code',
  }));
  final current = json?['current'] as Map<String, dynamic>?;
  if (current == null) return;
  weather.value = Weather(
    (current['temperature_2m'] as num).toDouble(),
    (current['weather_code'] as num).toInt(),
  );
  _weatherAt = DateTime.now();
}

/// Cari koordinat kota. Mengembalikan false bila tidak ditemukan.
Future<bool> setCity(String name) async {
  final json = await _getJson(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
    'name': name,
    'count': '1',
  }));
  final results = json?['results'] as List?;
  if (results == null || results.isEmpty) return false;
  final first = results.first as Map<String, dynamic>;
  settings.update(() {
    settings.city = first['name'] as String;
    settings.lat = (first['latitude'] as num).toDouble();
    settings.lon = (first['longitude'] as num).toDouble();
  });
  await refreshWeather(force: true);
  return true;
}

// ───────────────────────── Tanggal & zodiak ─────────────────────────

const dayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const dayLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const monthShort = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

String two(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
int hour12(DateTime d) => d.hour % 12 == 0 ? 12 : d.hour % 12;

int dayOfYear(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(d.year, 1, 1)).inDays + 1;
int daysInYear(int year) => DateTime.utc(year + 1, 1, 1).difference(DateTime.utc(year, 1, 1)).inDays;
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;
double dayFraction(DateTime d) => (d.hour * 3600 + d.minute * 60 + d.second) / 86400;

String zodiac(DateTime d) {
  // Tiap bulan: tanggal terakhir zodiak pertama di bulan itu.
  const cut = [19, 18, 20, 19, 20, 20, 22, 22, 22, 22, 21, 21];
  const signs = [
    'Capricorn', 'Aquarius', 'Pisces', 'Aries', 'Taurus', 'Gemini',
    'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius',
  ];
  final i = d.day <= cut[d.month - 1] ? d.month - 1 : d.month % 12;
  return signs[i];
}

/// Nilai "ramalan" hiburan: acak tapi tetap sama sepanjang hari.
List<double> fortune(DateTime today, DateTime birth) {
  final random = Random(today.year * 1000 + dayOfYear(today) + birth.month * 37 + birth.day);
  return List.generate(5, (_) => 0.2 + random.nextDouble() * 0.75);
}

/// Tombol terminal di tema hanya tampil bila sudah login Nordix.
final sudahLogin = ValueNotifier<bool>(false);
