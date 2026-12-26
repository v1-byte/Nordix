/// Pintu notifikasi sistem. Logika kapan harus memberi peringatan ada di
/// `state/alerts.dart`; kelas ini hanya menampilkannya.
abstract class AlertNotifier {
  Future<void> init();

  /// Minta izin notifikasi sistem. `true` jika diberikan.
  Future<bool> requestPermission();

  Future<void> showHighThreat({required int score});
}

/// Tidak melakukan apa-apa (web, test, platform tanpa dukungan).
class NoopAlertNotifier implements AlertNotifier {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> showHighThreat({required int score}) async {}
}
