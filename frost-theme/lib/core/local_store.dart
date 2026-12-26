import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpanan lokal sederhana (daftar JSON) untuk tugas dan catatan.
class LocalStore {
  /// null = belum pernah disimpan (pakai data awal).
  static Future<List<Map<String, dynamic>>?> readList(String key) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return null;
      return [for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeList(String key, List<Map<String, dynamic>> items) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, jsonEncode(items));
    } catch (_) {}
  }

  static Future<String?> readString(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeString(String key, String value) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {}
  }
}
