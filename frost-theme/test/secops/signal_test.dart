import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/terminal_engine.dart';
import 'package:frost_theme/secops/data/models.dart';
import 'package:frost_theme/secops/state/signal.dart';

void main() {
  test('jarak dan arah', () {
    const a = Titik(0, 0), utara = Titik(1, 0), timur = Titik(0, 1);
    expect(jarakMeter(a, utara), closeTo(111195, 100));
    expect(arahDerajat(a, utara), closeTo(0, .1));
    expect(arahDerajat(a, timur), closeTo(90, .1));
    expect(mataAngin(350), 'U');
    expect(mataAngin(90), 'T');
  });

  test('arah terkuat butuh putaran cukup dan beda nyata', () {
    final penuh = [for (var h = 0; h < 360; h += 45) (h.toDouble(), h == 90 ? -80 : -95)];
    expect(arahTerkuat(penuh)!.arah, 90);
    expect(arahTerkuat(penuh.take(3).toList()), isNull);
    expect(arahTerkuat([for (var h = 0; h < 360; h += 45) (h.toDouble(), -90)]), isNull);
  });

  test('kunci tidak tampil pada gema perintah', () {
    final r = runCommand('sinyal kunci pk.rahasia',
        stats: const Stats(
            attacks: 0, perMin: 0, blocked: 0, activeIps: 0, accuracy: 0, gauge: 0, nodeCount: 0),
        zoom: 1);
    expect(r.lines.single.map((s) => s.t).join(), isNot(contains('rahasia')));
  });
}
