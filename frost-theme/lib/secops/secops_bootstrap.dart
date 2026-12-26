// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/alert_notifier.dart';
import 'core/fonts.dart';
import 'core/local_alert_notifier.dart';
import 'core/palette.dart';
import 'core/responsive.dart';
import 'dashboard_page.dart';
import 'state/alerts.dart';
import 'state/prefs.dart';

/// Menyiapkan semua yang dulu ada di `main()` FORGE SEC-OPS (font,
/// preferensi, notifikasi) dan mengembalikan [ProviderContainer] untuk
/// dipasang di atas seluruh aplikasi Frost lewat `UncontrolledProviderScope`.
///
/// Dipanggil sekali dari `lib/main.dart`, setelah `WidgetsFlutterBinding.ensureInitialized()`.
Future<ProviderContainer> bootstrapSecOps() async {
  await configureFonts();
  final prefs = await SharedPreferences.getInstance();
  // Notifikasi sistem hanya di Android/iOS; di web/desktop tanpa dukungan: no-op.
  final AlertNotifier alerts = kIsWeb ? NoopAlertNotifier() : LocalAlertNotifier();
  try {
    await alerts.init();
  } catch (_) {/* platform belum dikonfigurasi: peringatan tetap muncul di dalam aplikasi */}
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      alertNotifierProvider.overrideWithValue(alerts),
    ],
  );
  return container;
}

/// Layar penuh FORGE SEC-OPS dengan tampilan aslinya (tema gelap, status bar
/// transparan, skala teks sistem dibatasi hanya di sini). Dibuka dari fitur
/// Terminal Frost; tombol/gestur kembali dan perintah `shell` menutupnya.
class SecOpsScreen extends StatelessWidget {
  const SecOpsScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const SecOpsScreen());

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: P.bg,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Theme(
          data: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: P.bg,
            colorScheme: ColorScheme.dark(primary: P.orange, secondary: P.cyan),
            useMaterial3: true,
          ),
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.0,
            maxScaleFactor: kMaxTextScale,
            child: const DashboardPage(),
          ),
        ),
      );
}
