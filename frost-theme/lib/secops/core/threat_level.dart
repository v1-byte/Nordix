/// Status ancaman keseluruhan, diturunkan dari skor aman (gauge 0–100).
enum ThreatLevel { aman, waspada, tinggi }

/// Di bawah angka ini status naik menjadi WASPADA / ANCAMAN TINGGI.
const double kWarnBelow = 82;
const double kHighBelow = 70;

/// Histeresis: status baru turun kembali hanya jika skor melewati batas
/// ditambah margin ini, supaya skor yang naik-turun di sekitar batas tidak
/// memicu peringatan berulang.
const double kHysteresis = 3;

/// Status menurut skor saja. Skor <= 0 berarti "belum ada data" (mis. server
/// belum mengirim apa pun) dan dianggap aman agar tidak memicu peringatan palsu.
ThreatLevel levelFor(double gauge) {
  if (gauge <= 0) return ThreatLevel.aman;
  if (gauge < kHighBelow) return ThreatLevel.tinggi;
  if (gauge < kWarnBelow) return ThreatLevel.waspada;
  return ThreatLevel.aman;
}

/// Status berikutnya dengan histeresis. Naik ke status lebih buruk langsung;
/// turun ke status lebih baik hanya setelah melewati batas + [kHysteresis].
ThreatLevel nextLevel(ThreatLevel current, double gauge) {
  final raw = levelFor(gauge);
  if (raw.index >= current.index) return raw;
  switch (current) {
    case ThreatLevel.tinggi:
      return gauge >= kHighBelow + kHysteresis ? raw : current;
    case ThreatLevel.waspada:
      return gauge >= kWarnBelow + kHysteresis ? raw : current;
    case ThreatLevel.aman:
      return raw;
  }
}

String levelLabel(ThreatLevel l) => switch (l) {
      ThreatLevel.aman => 'KONDISI AMAN',
      ThreatLevel.waspada => 'WASPADA',
      ThreatLevel.tinggi => 'ANCAMAN TINGGI',
    };
