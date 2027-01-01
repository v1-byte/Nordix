import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/palette.dart' as palette;

/// Konfigurasi global test:
/// - tanpa Google Fonts (tidak ada akses jaringan; golden memakai font Ahem)
/// - golden dibandingkan dengan toleransi kecil, karena anti-aliasing bisa
///   berbeda tipis antar OS/versi mesin render.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  palette.useGoogleFonts = false;
  final current = goldenFileComparator;
  if (current is LocalFileComparator) {
    goldenFileComparator =
        _TolerantComparator(Uri.parse('${current.basedir}test.dart'), 0.005);
  }
  await testMain();
}

class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile, this.tolerance);
  final double tolerance; // 0.005 = 0,5% piksel boleh berbeda

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) return true;
    final error = await generateFailureOutput(result, golden, basedir);
    throw FlutterError(error);
  }
}
