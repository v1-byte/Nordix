import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Jika file font ada di `google_fonts/` (lihat tool/fetch_assets.sh), pakai itu
/// dan matikan pengunduhan saat runtime -> teks sama persis offline dan tanpa
/// permintaan ke server Google. Jika belum ada, pengunduhan tetap menyala.
Future<bool> configureFonts() async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final bundled = manifest
        .listAssets()
        .any((a) => a.startsWith('google_fonts/') && a.endsWith('.ttf'));
    GoogleFonts.config.allowRuntimeFetching = !bundled;
    if (bundled) {
      LicenseRegistry.addLicense(() async* {
        try {
          final text = await rootBundle.loadString('google_fonts/OFL.txt');
          yield LicenseEntryWithLineBreaks(
              ['Barlow Condensed', 'JetBrains Mono'], text);
        } catch (_) {}
      });
    }
    return bundled;
  } catch (_) {
    return false;
  }
}
