import 'dart:io';
import 'dart:typed_data';

const _host = 'speed.cloudflare.com';
const _unduhByte = 10000000;
const _unggahByte = 4000000;

double mbps(int byte, Duration lama) =>
    lama.inMicroseconds <= 0 ? 0 : byte * 8 / lama.inMicroseconds;

/// (median, jitter) dalam milidetik. Jitter = rata-rata selisih antar ukuran.
(double, double) ringkasPing(List<double> ms) {
  final urut = [...ms]..sort();
  final n = urut.length;
  final median = n.isOdd ? urut[n ~/ 2] : (urut[n ~/ 2 - 1] + urut[n ~/ 2]) / 2;
  var selisih = 0.0;
  for (var i = 1; i < ms.length; i++) {
    selisih += (ms[i] - ms[i - 1]).abs();
  }
  return (median, ms.length < 2 ? 0 : selisih / (ms.length - 1));
}

/// Uji kecepatan ke server Cloudflare terdekat. Memakai sekitar 14 MB.
class UjiCepat {
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  bool dibatalkan = false;

  void batal() {
    dibatalkan = true;
    _client.close(force: true);
  }

  Future<HttpClientResponse> _cek(HttpClientResponse res) async {
    if (res.statusCode != 200) throw HttpException('server menjawab ${res.statusCode}');
    return res;
  }

  Future<void> jalankan(void Function(String nama, String nilai) lapor) async {
    try {
      final ping = <double>[];
      for (var i = 0; i < 7 && !dibatalkan; i++) {
        final jam = Stopwatch()..start();
        final res = await _cek(await (await _client.getUrl(Uri.https(_host, '/__down', {'bytes': '0'})))
            .close()
            .timeout(const Duration(seconds: 10)));
        await res.drain<void>();
        // Permintaan pertama ikut membuka koneksi, jadi tidak dihitung.
        if (i > 0) ping.add(jam.elapsedMicroseconds / 1000);
      }
      if (dibatalkan) return;
      final (median, jitter) = ringkasPing(ping);
      lapor('ping', '${median.round()} ms (jitter ${jitter.toStringAsFixed(1)} ms)');

      // Unduh: berhenti setelah 10 detik walau belum habis.
      final res = await _cek(await (await _client
              .getUrl(Uri.https(_host, '/__down', {'bytes': '$_unduhByte'})))
          .close()
          .timeout(const Duration(seconds: 15)));
      final jam = Stopwatch()..start();
      var diterima = 0;
      await for (final potong in res.timeout(const Duration(seconds: 10))) {
        diterima += potong.length;
        if (jam.elapsed.inSeconds >= 10 || dibatalkan) break;
      }
      if (dibatalkan) return;
      lapor('unduh', '${mbps(diterima, jam.elapsed).toStringAsFixed(2)} Mbps');

      final req = await _client.postUrl(Uri.https(_host, '/__up'));
      req.headers.contentType = ContentType.binary;
      req.contentLength = _unggahByte;
      final data = Uint8List(_unggahByte);
      final jamUp = Stopwatch()..start();
      req.add(data);
      final up = await _cek(await req.close().timeout(const Duration(seconds: 60)));
      await up.drain<void>();
      if (dibatalkan) return;
      lapor('unggah', '${mbps(_unggahByte, jamUp.elapsed).toStringAsFixed(2)} Mbps');
    } catch (_) {
      // Koneksi yang diputus oleh batal() bukan galat.
      if (!dibatalkan) rethrow;
    } finally {
      _client.close(force: true);
    }
  }
}
