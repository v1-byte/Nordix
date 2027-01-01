import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/local_store.dart';
import '../core/native_bridge.dart';

class AppInfo {
  const AppInfo(this.package, this.label, this.icon, [this.mono]);
  final String package;
  final String label;
  final Uint8List icon;

  /// Bentuk monokrom ikon (Android 13+), null bila tidak ada.
  final Uint8List? mono;
}

/// Daftar aplikasi terpasang dan aplikasi yang disematkan di dock (maks. 4).
class AppsRepository {
  AppsRepository._();
  static final AppsRepository instance = AppsRepository._();

  static const maxPins = 4;

  /// Jumlah ikon desktop (kolom kiri tema GNOME Conky).
  static const maxDesktop = 3;

  /// Naik tiap data berubah; dengarkan untuk membangun ulang UI.
  final ValueNotifier<int> version = ValueNotifier(0);
  List<AppInfo> apps = const [];
  List<String> pins = [];

  /// Aplikasi yang ditaruh di desktop tema (terpisah dari dock).
  List<String> desktop = [];
  bool _loading = false;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final raw = await NativeBridge.listApps();
      apps = [
        for (final m in raw) AppInfo(m['package'] as String, m['label'] as String, m['icon'] as Uint8List, m['mono'] as Uint8List?),
      ];
      final saved = await LocalStore.readList('dock_pins');
      pins = saved != null
          ? [for (final m in saved) m['p'] as String]
          : (await NativeBridge.defaultApps()).take(maxPins).toList();
      final savedDesktop = await LocalStore.readList('desktop_pins');
      desktop = savedDesktop != null ? [for (final m in savedDesktop) m['p'] as String] : [];
      _loaded = true;
    } catch (_) {
      // Di luar Android tidak ada saluran native.
    }
    _loading = false;
    version.value++;
  }

  Future<void> reload() {
    _loaded = false;
    return ensureLoaded();
  }

  AppInfo? byPackage(String p) {
    for (final a in apps) {
      if (a.package == p) return a;
    }
    return null;
  }

  bool isPinned(String p) => pins.contains(p);

  bool isDesktop(String p) => desktop.contains(p);

  /// Mengembalikan false bila desktop penuh.
  bool toggleDesktop(String p) {
    if (desktop.contains(p)) {
      desktop.remove(p);
    } else {
      if (desktop.length >= maxDesktop) return false;
      desktop.add(p);
    }
    LocalStore.writeList('desktop_pins', [for (final x in desktop) {'p': x}]);
    version.value++;
    return true;
  }

  /// Mengembalikan false bila dock penuh.
  bool togglePin(String p) {
    if (pins.contains(p)) {
      pins.remove(p);
    } else {
      if (pins.length >= maxPins) return false;
      pins.add(p);
    }
    LocalStore.writeList('dock_pins', [for (final x in pins) {'p': x}]);
    version.value++;
    return true;
  }
}
