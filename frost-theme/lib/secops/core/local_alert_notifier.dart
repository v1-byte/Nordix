import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alert_notifier.dart';

/// Notifikasi lokal Android/iOS. Perlu konfigurasi platform (lihat README).
class LocalAlertNotifier implements AlertNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(const InitializationSettings(android: android, iOS: darwin));
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await init();
      final a = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (a != null) return await a.requestNotificationsPermission() ?? false;
      final i = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (i != null) {
        return await i.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }
    } catch (_) {}
    return false;
  }

  @override
  Future<void> showHighThreat({required int score}) async {
    try {
      await init();
      await _plugin.show(
        1001,
        'Ancaman tinggi terdeteksi',
        'Skor aman turun ke $score/100. Buka AEGIS untuk detail.',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'forge_threat_high',
            'Peringatan ancaman tinggi',
            channelDescription: 'Pemberitahuan saat status berubah ke ancaman tinggi',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {
      // Gagal menampilkan notifikasi tidak boleh menjatuhkan aplikasi.
    }
  }
}
