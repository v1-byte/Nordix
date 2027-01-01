import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpanan preferensi. `null` = tidak menyimpan apa-apa (default di test);
/// `main.dart` menimpanya dengan instance sungguhan.
final sharedPrefsProvider = Provider<SharedPreferences?>((ref) => null);
