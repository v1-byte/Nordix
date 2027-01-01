import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Kumpulan warna S-Terminal / SEC-OPS pada satu waktu.
@immutable
class PaletteData {
  const PaletteData({
    required this.bg,
    required this.panel,
    required this.panel2,
    required this.mapBg,
    required this.orange,
    required this.cyan,
    required this.green,
    required this.red,
    required this.warn,
    required this.steel,
    required this.dim,
    required this.ink,
    required this.soft,
    required this.mute,
    required this.faint,
    required this.teal,
    required this.line,
    required this.line18,
    required this.line25,
    required this.line30,
    this.hue = 210,
    this.sat = .58,
    this.custom = false,
  });

  /// Nuansa dan saturasi dasar latar/teks (dipakai [P.tone]).
  final double hue, sat;

  /// false = palet bawaan; [P.tone] tidak mengubah apa pun.
  final bool custom;

  final Color bg, panel, panel2, mapBg;
  final Color orange, cyan, green, red, warn;
  final Color steel, dim, ink, soft, mute, faint, teal;
  final Color line, line18, line25, line30;

  /// Warna dari CSS variable aplikasi asli (dipakai bila tidak ada tema aktif).
  static const defaults = PaletteData(
    bg: Color(0xFF04090F),
    panel: Color(0xFF07101B),
    panel2: Color(0xFF0A1624),
    mapBg: Color(0xFF050D17),
    orange: Color(0xFFFF9500),
    cyan: Color(0xFF35B6E8),
    green: Color(0xFF35F2B6),
    red: Color(0xFFFF4D5E),
    warn: Color(0xFFFF9500),
    steel: Color(0xFF33475C),
    dim: Color(0xFF7E93A8),
    ink: Color(0xFFC4D8E8),
    soft: Color(0xFFA9C2D8),
    // Kontras terhadap panel >= 4,5:1 (WCAG AA) untuk teks kecil.
    mute: Color(0xFF7A8EA2),
    faint: Color(0xFF71859A),
    teal: Color(0xFF1F9D84),
    line: Color(0x385F87AA), // rgba(95,135,170,.22)
    line18: Color(0x2E5F87AA),
    line25: Color(0x405F87AA),
    line30: Color(0x4D5F87AA),
  );

  /// Menurunkan palet dari seed tema Frost.
  ///
  /// - Latar tetap **gelap** untuk tema terang maupun gelap: peta memakai tile
  ///   gelap dan HUD dirancang di atas latar gelap. Tema terang memakai warna
  ///   dasar dari `accent2` sebagai nuansa latar.
  /// - `accent1` menjadi aksen utama (`orange`, dan `teal`), `accent2` menjadi
  ///   aksen sekunder (`cyan`).
  /// - Warna bermakna (`green` aman, `red` blokir, `warn` waspada) tidak
  ///   mengikuti tema agar status tetap terbaca sama di tema mana pun.
  /// - Semua teks dan aksen dinaikkan terangnya bila perlu sampai kontras
  ///   >= 4,5:1 terhadap `panel2` (WCAG AA).
  factory PaletteData.fromSeeds({
    required Color accent1,
    required Color accent2,
    required Color neutral1,
    required bool dark,
  }) {
    final base = HSLColor.fromColor(dark ? neutral1 : accent2);
    final hue = base.hue;
    final sat = (base.saturation * 1.5).clamp(0.0, dark ? 0.6 : 0.5).toDouble();
    Color hsl(double s, double l, [double a = 1]) => HSLColor.fromAHSL(a, hue, s.clamp(0.0, 1.0).toDouble(), l).toColor();

    final bg = hsl(sat, .037);
    final panel = hsl(sat, .067);
    final panel2 = hsl(sat, .092);
    final mapBg = hsl(sat, .043);

    Color text(double s, double l) => ensureContrast(hsl(s, l), panel2, 4.5);
    final ink = text(sat * .7, .84);
    final soft = text(sat * .65, .75);
    final dim = text(sat * .4, .58);
    final mute = text(sat * .4, .57);
    final faint = text(sat * .4, .56);

    Color accent(Color seed) => ensureContrast(seed, panel2, 4.5);
    final a1 = accent(accent1);
    final a2 = accent(accent2);
    final teal = HSLColor.fromColor(accent1).withLightness(.4).toColor();

    return PaletteData(
      bg: bg,
      panel: panel,
      panel2: panel2,
      mapBg: mapBg,
      orange: a1,
      cyan: a2,
      green: defaults.green,
      red: defaults.red,
      warn: defaults.warn,
      steel: hsl(sat.clamp(0.0, .35).toDouble(), .28),
      dim: dim,
      ink: ink,
      soft: soft,
      mute: mute,
      faint: faint,
      teal: teal,
      line: hsl(.35, .55, .22),
      line18: hsl(.35, .55, .18),
      line25: hsl(.35, .55, .25),
      line30: hsl(.35, .55, .30),
      hue: hue,
      sat: sat,
      custom: true,
    );
  }
}

/// Rasio kontras WCAG antara dua warna (1..21).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

/// Menaikkan kecerahan [c] (nuansa dan saturasi tetap) sampai kontrasnya
/// terhadap [bg] minimal [ratio]. Mengembalikan [c] bila sudah cukup.
Color ensureContrast(Color c, Color bg, double ratio) {
  if (contrastRatio(c, bg) >= ratio) return c;
  final h = HSLColor.fromColor(c);
  var l = h.lightness;
  while (l < .98) {
    l += .01;
    final next = h.withLightness(l).toColor();
    if (contrastRatio(next, bg) >= ratio) return next;
  }
  return h.withLightness(.98).toColor();
}

/// Warna aplikasi. Dibaca lewat getter sehingga berubah saat tema aktif
/// berganti ([apply] / [reset]). Karena itu **tidak boleh** dipakai di
/// konteks `const` atau sebagai nilai bawaan parameter.
class P {
  P._();
  static PaletteData _d = PaletteData.defaults;

  static PaletteData get current => _d;
  static void apply(PaletteData d) {
    _d = d;
    _memo.clear();
  }

  static void reset() => apply(PaletteData.defaults);

  static final _memo = <int, Color>{};

  /// Menyesuaikan warna literal desain asli (gradasi, bayangan, tepi) ke tema
  /// aktif tanpa mengubah kecerahan dan alfanya:
  ///  - keluarga oranye (nuansa 10-55) -> `accent1`
  ///  - keluarga cyan (185-205)        -> `accent2`
  ///  - biru kelabu (205-240): sangat gelap -> nuansa latar, selebihnya -> nuansa teks
  ///  - abu-abu, putih, hitam, hijau, merah, dll. tidak berubah.
  /// Pada palet bawaan mengembalikan warna yang sama persis.
  static Color tone(Color c) {
    final d = _d;
    if (!d.custom) return c;
    return _memo[c.toARGB32()] ??= _retone(c, d);
  }

  static Color _retone(Color c, PaletteData d) {
    final h = HSLColor.fromColor(c);
    if (h.saturation < .1) return c;
    final hue = h.hue;
    Color make(double nh, double ns) =>
        HSLColor.fromAHSL(h.alpha, nh, ns.clamp(0.0, 1.0).toDouble(), h.lightness).toColor();
    if (hue >= 10 && hue <= 55) {
      final t = HSLColor.fromColor(d.orange);
      return make(t.hue, h.saturation * t.saturation);
    }
    if (hue >= 185 && hue < 205) {
      final t = HSLColor.fromColor(d.cyan);
      return make(t.hue, h.saturation * t.saturation / .8);
    }
    if (hue >= 205 && hue <= 240) {
      return h.lightness < .1
          ? make(d.hue, d.sat)
          : make(d.hue, h.saturation < d.sat * .7 ? h.saturation : d.sat * .7);
    }
    return c;
  }

  static Color get bg => _d.bg;
  static Color get panel => _d.panel;
  static Color get panel2 => _d.panel2;
  static Color get orange => _d.orange;
  static Color get cyan => _d.cyan;
  static Color get green => _d.green;
  static Color get red => _d.red;

  /// Warna status "waspada" (bermakna, tidak mengikuti tema).
  static Color get warn => _d.warn;
  static Color get steel => _d.steel;
  static Color get dim => _d.dim;
  static Color get ink => _d.ink;
  static Color get soft => _d.soft;
  static Color get mute => _d.mute;
  static Color get faint => _d.faint;
  static Color get teal => _d.teal;
  static Color get mapBg => _d.mapBg;

  static Color get line => _d.line;
  static Color get line18 => _d.line18;
  static Color get line25 => _d.line25;
  static Color get line30 => _d.line30;
}

const _tab = [FontFeature.tabularFigures()];

/// Ukuran teks terkecil yang dipakai aplikasi (sebelum pengaturan sistem).
const double kMinFontSize = 11;

/// Skala keterbacaan: ukuran desain asli (6,5-13 px) dipetakan linear ke
/// 11-13 px sehingga urutan hierarki tetap, tetapi tidak ada teks di bawah
/// [kMinFontSize]. Ukuran >= 13 tidak diubah. Hasilnya masih dikalikan
/// pengaturan ukuran teks sistem oleh Flutter (TextScaler).
double rs(double size) {
  if (size >= 13) return size;
  final t = ((size - 6.5) / (13 - 6.5)).clamp(0.0, 1.0).toDouble();
  return (kMinFontSize + t * (13.0 - kMinFontSize)).toDouble();
}

/// Matikan di test agar tidak mengunduh font (golden test memakai font Ahem
/// bawaan flutter_test, hasilnya deterministik di semua mesin).
@visibleForTesting
bool useGoogleFonts = true;

TextStyle tx(double size,
        {Color? color,
        FontWeight w = FontWeight.w400,
        double? ls,
        double? h}) =>
    !useGoogleFonts
        ? TextStyle(fontSize: rs(size), color: color ?? P.ink, fontWeight: w, letterSpacing: ls, height: h)
        : GoogleFonts.jetBrainsMono(
            fontSize: rs(size),
            color: color ?? P.ink,
            fontWeight: w,
            letterSpacing: ls,
            height: h);

TextStyle cond(double size,
        {Color? color,
        FontWeight w = FontWeight.w700,
        double? ls,
        double? h,
        List<Shadow>? shadows}) =>
    !useGoogleFonts
        ? TextStyle(
            fontSize: rs(size),
            color: color ?? Colors.white,
            fontWeight: w,
            letterSpacing: ls,
            height: h,
            shadows: shadows,
            fontFeatures: _tab)
        : GoogleFonts.barlowCondensed(
        fontSize: rs(size),
        color: color ?? Colors.white,
        fontWeight: w,
        letterSpacing: ls,
        height: h,
        shadows: shadows,
        fontFeatures: _tab);

TextStyle mono(double size,
        {Color? color, FontWeight w = FontWeight.w400, double? h}) =>
    !useGoogleFonts
        ? TextStyle(fontSize: rs(size), color: color ?? P.ink, fontWeight: w, height: h)
        : GoogleFonts.jetBrainsMono(
            fontSize: rs(size), color: color ?? P.ink, fontWeight: w, height: h);

/// 12345 -> "12.345" (format id-ID)
String fmt(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// 3.5 -> "3,5"
String dec(double v, [int d = 1]) => v.toStringAsFixed(d).replaceAll('.', ',');
