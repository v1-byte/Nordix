import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang rilis: memastikan GeoJSON yang dibundel valid dan memuat negara yang
/// dipakai peta. Dilewati (skip) bila file belum diunduh (tool/fetch_assets.sh).
void main() {
  final file = File('assets/geo/countries.geojson');
  final missing = !file.existsSync();

  test('countries.geojson valid dan memuat negara yang diwarnai peta', () {
    final j = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final features = j['features'] as List;
    expect(features.length, greaterThan(150));

    String iso(dynamic f) {
      final p = (f['properties'] ?? {}) as Map;
      return (p['ADM0_A3'] ?? p['ISO_A3'] ?? p['iso_a3'] ?? f['id'] ?? '').toString();
    }

    final codes = features.map(iso).toSet();
    for (final c in ['IDN', 'SGP', 'USA', 'IND', 'AUS', 'DEU', 'GBR', 'JPN']) {
      expect(codes, contains(c));
    }
    for (final f in features) {
      expect(f['geometry'], isNotNull, reason: iso(f));
    }
  }, skip: missing ? 'assets/geo/countries.geojson belum ada — jalankan tool/fetch_assets.sh' : false);

  final fonts = Directory('google_fonts');
  const needed = [
    'BarlowCondensed-SemiBold.ttf',
    'BarlowCondensed-Bold.ttf',
    'JetBrainsMono-Regular.ttf',
    'JetBrainsMono-Bold.ttf',
    'JetBrainsMono-ExtraBold.ttf',
    'OFL.txt',
  ];
  final haveAny = fonts.existsSync() &&
      fonts.listSync().any((e) => e.path.endsWith('.ttf'));

  test('font lengkap untuk semua bobot yang dipakai (dan lisensi OFL ikut)', () {
    for (final n in needed) {
      expect(File('google_fonts/$n').existsSync(), isTrue, reason: n);
    }
  }, skip: haveAny ? false : 'font belum diunduh — jalankan tool/fetch_assets.sh');
}
