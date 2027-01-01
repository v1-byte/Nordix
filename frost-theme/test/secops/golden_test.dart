import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/palette.dart';
import 'package:frost_theme/secops/widgets/charts.dart';

/// Golden test. Buat/perbarui gambar acuan dengan:
///   flutter test --update-goldens test/golden_test.dart
/// lalu commit isi test/goldens/.
Widget frame(Widget child, {double w = 240, double h = 200}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: P.bg,
        body: Center(
          child: RepaintBoundary(
            key: const ValueKey('golden'),
            child: Container(
              width: w,
              height: h,
              color: P.panel,
              padding: const EdgeInsets.all(12),
              child: child,
            ),
          ),
        ),
      ),
    );

Future<void> check(WidgetTester t, Widget w, String file,
    {double width = 240, double height = 200}) async {
  await t.binding.setSurfaceSize(const Size(400, 400));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(frame(w, w: width, h: height));
  await t.pumpAndSettle();
  await expectLater(find.byKey(const ValueKey('golden')), matchesGoldenFile('goldens/$file'));
}

void main() {
  group('gauge', () {
    for (final v in [12.0, 55.0, 87.0]) {
      testWidgets('nilai ${v.round()}', (t) async {
        await check(t, GaugeWidget(val: v), 'gauge_${v.round()}.png');
      });
    }
  });

  group('bar', () {
    const values = [38.0, 52.0, 44.0, 61.0, 35.0, 48.0, 55.0, 29.0, 42.0, 56.0];
    const big = [30.0, 85.0, 40.0, 92.0, 55.0, 70.0, 20.0, 95.0, 60.0, 45.0];

    testWidgets('bar trafik', (t) async {
      await check(
        t,
        const BarsRow(values: values, height: 104, gap: 3, radius: 2, deco: trafficBar),
        'bars_traffic.png',
        height: 130,
      );
    });

    testWidgets('bar besar (batang > 78 menyala)', (t) async {
      await check(
        t,
        const BarsRow(
            values: big, height: 112, gap: 3, radius: 3, clampMin: true, deco: bigBar),
        'bars_big.png',
        height: 140,
      );
    });

    testWidgets('bar kecil selang-seling oranye/cyan', (t) async {
      await check(
        t,
        const BarsRow(
            values: big, height: 112, gap: 4, radius: 3, clampMin: true, deco: smallBar),
        'bars_small.png',
        height: 140,
      );
    });
  });

  group('donut & pie', () {
    testWidgets('donut', (t) async {
      await check(
        t,
        const Center(
            child: DonutWidget(
                data: [52, 31, 17], size: 100, center: '52%', sub: 'PHISHING')),
        'donut.png',
      );
    });

    testWidgets('pie', (t) async {
      await check(
        t,
        const Center(child: PieWidget(data: [46, 34, 20], size: 100)),
        'pie.png',
      );
    });
  });
}
