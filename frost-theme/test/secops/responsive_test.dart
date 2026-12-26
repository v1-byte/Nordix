import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/palette.dart';
import 'package:frost_theme/secops/core/responsive.dart';
import 'package:frost_theme/secops/widgets/common.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.red / 255) + 0.7152 * f(c.green / 255) + 0.0722 * f(c.blue / 255);
}

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('rs() skala keterbacaan', () {
    test('tidak ada teks di bawah ukuran minimum', () {
      for (final s in <double>[6.5, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12.5]) {
        expect(rs(s), greaterThanOrEqualTo(kMinFontSize), reason: 'ukuran $s');
      }
    });

    test('urutan hierarki tetap (monoton naik)', () {
      var prev = 0.0;
      for (final s in <double>[6.5, 7.5, 8, 9, 10, 11, 12.5, 13, 15, 19, 32]) {
        expect(rs(s), greaterThanOrEqualTo(prev));
        prev = rs(s);
      }
    });

    test('ukuran >= 13 tidak diubah', () {
      expect(rs(13), 13);
      expect(rs(19), 19);
      expect(rs(32), 32);
    });
  });

  group('kelas layar', () {
    test('ambang', () {
      expect(screenClassOf(360), ScreenClass.compact);
      expect(screenClassOf(599), ScreenClass.compact);
      expect(screenClassOf(600), ScreenClass.medium);
      expect(screenClassOf(899), ScreenClass.medium);
      expect(screenClassOf(900), ScreenClass.expanded);
      expect(screenClassOf(1280), ScreenClass.expanded);
    });
  });

  group('columnsFor', () {
    test('ponsel potret = 2 kolom', () => expect(columnsFor(344, 1.0), 2));
    test('tablet/lebar = 3 kolom', () => expect(columnsFor(744, 1.0), 3));
    test('teks besar menurunkan jumlah kolom', () {
      expect(columnsFor(344, 1.3), 1);
      expect(columnsFor(744, 2.0), 2);
    });
    test('skala < 1 tidak menambah kolom', () => expect(columnsFor(344, 0.8), 2));
    test('selalu minimal 1', () => expect(columnsFor(80, 2.0), 1));
  });

  group('tinggi peta', () {
    test('layar tinggi: tinggi dasar', () {
      expect(mapHeightFor(360, 800), 440);
      expect(mapHeightFor(700, 1000), 540);
    });
    test('landscape ponsel pendek: tidak lebih tinggi dari layar', () {
      expect(mapHeightFor(800, 360), 324);
      expect(mapHeightFor(800, 200), 300); // batas bawah
    });
  });

  group('kontras warna teks redup (WCAG AA 4,5:1)', () {
    test('mute, dim, faint, soft di atas panel', () {
      for (final c in [P.mute, P.dim, P.faint, P.soft, P.ink]) {
        expect(contrast(c, P.panel), greaterThanOrEqualTo(4.5));
      }
    });
    test('mute di atas panel2 (chip nonaktif)', () {
      expect(contrast(P.mute, P.panel2), greaterThanOrEqualTo(4.5));
    });
  });

  group('area sentuh', () {
    Future<Size> sizeOf(WidgetTester t, Widget w) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: Align(alignment: Alignment.topLeft, child: w))));
      return t.getSize(find.byWidget(w));
    }

    testWidgets('IconBtn minimal 40x44', (t) async {
      final s = await sizeOf(t, IconBtn(label: 'x', icon: Icons.add, onTap: () {}));
      expect(s.width, greaterThanOrEqualTo(40));
      expect(s.height, greaterThanOrEqualTo(44));
    });

    testWidgets('ToggleChip utama minimal 44 px tinggi', (t) async {
      final s = await sizeOf(t, ToggleChip(label: 'Wilayah', on: true, onTap: () {}));
      expect(s.height, greaterThanOrEqualTo(44));
    });

    testWidgets('ToggleChip kolom minimal 40 px tinggi', (t) async {
      final s = await sizeOf(
          t, ToggleChip(label: 'Log', on: false, big: false, onTap: () {}));
      expect(s.height, greaterThanOrEqualTo(40));
    });

    testWidgets('chip tetap bisa diketuk di seluruh area sentuh', (t) async {
      var taps = 0;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Align(
                  alignment: Alignment.topLeft,
                  child: ToggleChip(label: 'Log', on: false, big: false, onTap: () => taps++)))));
      final r = t.getRect(find.byType(ToggleChip));
      await t.tapAt(Offset(r.center.dx, r.top + 2)); // tepi atas area sentuh
      expect(taps, 1);
    });
  });
}
