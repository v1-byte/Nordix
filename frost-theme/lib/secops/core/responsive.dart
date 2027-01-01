import 'dart:math';

import 'package:flutter/widgets.dart';

/// Kelas lebar layar. Dipakai untuk memilih tata letak.
enum ScreenClass { compact, medium, expanded }

/// < 600 px: ponsel potret. 600-899: ponsel landscape kecil / tablet potret.
/// >= 900: tablet, landscape, desktop -> tata letak dua panel.
const double kMediumBreakpoint = 600;
const double kExpandedBreakpoint = 900;

/// Batas atas skala teks sistem yang dihormati aplikasi.
const double kMaxTextScale = 2.0;

/// Lebar maksimum isi halaman.
const double kMaxContentWidth = 1280;

ScreenClass screenClassOf(double width) => width >= kExpandedBreakpoint
    ? ScreenClass.expanded
    : width >= kMediumBreakpoint
        ? ScreenClass.medium
        : ScreenClass.compact;

/// Lebar minimum satu kartu kolom data pada skala teks 1,0. Dengan teks 11-13 px
/// dan angka 6-7 digit, di bawah ini label mulai terpotong.
const double kColumnCardMinWidth = 168;

/// Jumlah kolom data per baris yang muat di [available] px. Skala teks sistem
/// memperbesar lebar minimum, jadi pada teks besar kolom turun menjadi 1.
int columnsFor(double available, double textScale, {int max = 3}) {
  final minW = kColumnCardMinWidth * (textScale < 1 ? 1 : textScale);
  return (available / minW).floor().clamp(1, max).toInt();
}

/// Skala teks efektif (setelah dibatasi di MaterialApp.builder).
double textScaleOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) / 14;

/// Tinggi peta menurut lebar panel dan tinggi layar (landscape ponsel pendek).
double mapHeightFor(double width, double screenHeight) {
  final base = width >= kMediumBreakpoint ? 540.0 : 440.0;
  return min(base, max(300.0, screenHeight * .9));
}
