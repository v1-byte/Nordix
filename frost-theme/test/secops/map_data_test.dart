import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/widgets/region_map.dart';

void main() {
  test('peta tetap jalan saat server hanya mengirim sebagian negara', () {
    const countries = [NamedVal('China', 100), NamedVal('Indonesia', 40)];
    expect(intensityOf(countries, regions[0]), 40);
    expect(intensityOf(countries, regions[1]), 0);
    expect(intensityOf(const [], regions[2]), 0);
    expect(countryValue(countries, 'USA'), isNull);
    expect(countryValue(const [], 'GBR'), isNull);
  });
}
