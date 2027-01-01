import 'models.dart';

/// Satu-satunya pintu data untuk UI. UI tidak tahu apakah data berasal dari
/// simulator lokal atau server sungguhan.
abstract class ThreatDataSource {
  /// Potret terkini (dipakai sebagai nilai awal provider).
  ThreatSnapshot get current;

  /// Aliran potret baru. Broadcast: boleh didengar berkali-kali.
  Stream<ThreatSnapshot> get snapshots;

  /// Mulai menghasilkan/menerima data. Aman dipanggil berulang.
  void start();

  /// Jeda/lanjut. Saat dijeda, data baru tidak dipublikasikan ke UI.
  void setLive(bool live);

  /// Dipanggil perintah `scan` terminal untuk tiap port yang ditemukan.
  /// Implementasi jarak jauh boleh meneruskannya ke server atau mengabaikannya.
  void scanStep();

  /// Segarkan sekarang (tarik-untuk-segarkan). Selesai saat data baru tiba
  /// atau batas waktu habis. Simulator: satu langkah paksa, walau sedang dijeda.
  Future<void> refresh();

  void dispose();
}
