import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/speed_test.dart';
import 'package:frost_theme/secops/state/rekam.dart';

void main() {
  final r = Rekaman(titik: [
    TitikUkur(DateTime.utc(2026, 1, 2), -5.1477, 119.4327, 12, 5, -101),
    TitikUkur(DateTime.utc(2026, 1, 2, 0, 0, 3), -5.1478, 119.4328, 13, 4, -82),
  ]);

  test('csv dan kml memuat semua titik', () {
    final csv = csvRekam(r).trim().split('\n');
    expect(csv, hasLength(3));
    expect(csv[1], contains('-5.147700,119.432700,12.0,5.0,-101,seluler'));
    expect(kmlRekam(r), contains('<coordinates>119.432800,-5.147800,13.0</coordinates>'));
    expect(r.terbaik!.dbm, -82);
  });

  test('hitungan speedtest', () {
    expect(mbps(1000000, const Duration(seconds: 1)), 8);
    final (median, jitter) = ringkasPing([10, 30, 20]);
    expect(median, 20);
    expect(jitter, 15);
  });
}
