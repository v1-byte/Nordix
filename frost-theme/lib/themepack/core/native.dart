import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Jembatan ke kode Android (MainActivity.kt). Semua aman bila gagal.
class Native {
  static const _channel = MethodChannel('theme_pack/native');

  static Future<T?> _call<T>(String method, [Object? arg]) async {
    try {
      return await _channel.invokeMethod<T>(method, arg);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<Object?, Object?>?> battery() => _call<Map<Object?, Object?>>('battery');
  static Future<Map<Object?, Object?>?> stats() => _call<Map<Object?, Object?>>('stats');
  static Future<List<Object?>?> notifs() => _call<List<Object?>>('notifs');
  static Future<bool> notifOpen(String key) async => await _call<bool>('notifOpen', key) ?? false;
  static Future<void> notifDismiss(String key) => _call<void>('notifDismiss', key);
  static Future<void> notifClear() => _call<void>('notifClear');
  static Future<String?> load() => _call<String>('load');
  static Future<void> save(String json) => _call<void>('save', json);
  static Future<List<Object?>?> apps() => _call<List<Object?>>('apps');
  static Future<Uint8List?> icon(String key) => _call<Uint8List>('icon', key);
  static Future<bool> openApp(String package, {String? profile}) async =>
      await _call<bool>('openApp', profile == null ? package : {'package': package, 'profile': profile}) ?? false;
  static Future<bool> open(String kind) async => await _call<bool>('open', kind) ?? false;
  static Future<bool> appInfo(String package, {String? profile}) async =>
      await _call<bool>('appInfo', profile == null ? package : {'package': package, 'profile': profile}) ?? false;
  static Future<bool> isDefaultHome() async => await _call<bool>('isDefaultHome') ?? false;

  static void onHome(VoidCallback callback) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'home') callback();
    });
  }
}
