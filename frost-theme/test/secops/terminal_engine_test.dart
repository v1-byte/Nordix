import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/secops/core/palette.dart';
import 'package:frost_theme/secops/core/terminal_engine.dart';
import 'package:frost_theme/secops/data/models.dart';

const stats = Stats(
  attacks: 132449,
  perMin: 374,
  blocked: 100018,
  activeIps: 1924,
  accuracy: 99.7,
  gauge: 87,
  nodeCount: 26,
);

String text(Line l) => l.map((s) => s.t).join();
List<String> out(CommandResult r) => r.lines.map(text).toList();
CommandResult run(String c, {double zoom = 1}) =>
    runCommand(c, stats: stats, zoom: zoom);

void main() {
  test('baris kosong hanya menampilkan prompt', () {
    final r = run('   ');
    expect(r.lines, hasLength(1));
    expect(text(r.lines.single), 'forge@aegis:~\$ ');
  });

  test('help memuat semua perintah dan gema perintah', () {
    final r = run('help');
    expect(out(r).first, 'forge@aegis:~\$ help');
    final body = out(r).join('\n');
    for (final c in helpCommands) {
      expect(body, contains(c));
    }
  });

  test('status memakai format angka id-ID dari data', () {
    final body = out(run('status')).join('\n');
    expect(body, contains('132.449 hari ini'));
    expect(body, contains('374/mnt'));
    expect(body, contains('100.018'));
    expect(body, contains('87/100'));
    expect(body, contains('node 26'));
  });

  test('server hanya menerima wss dan menyamarkan token', () {
    final r = run('server wss://contoh.id:8765/?token=rahasia');
    expect(r.serverUrl, 'wss://contoh.id:8765/?token=rahasia');
    expect(out(r).join(), isNot(contains('rahasia')));
    expect(run('server off').serverUrl, '');
    expect(run('server ws://contoh.id:8765/?token=rahasia').serverUrl, isNull);
    expect(run('server http://contoh.id').serverUrl, isNull);
  });

  test('clear meminta layar dikosongkan tanpa baris', () {
    final r = run('clear');
    expect(r.clear, isTrue);
    expect(r.lines, isEmpty);
  });

  test('scan meminta urutan pindai dan punya daftar port', () {
    final r = run('scan');
    expect(r.startScan, isTrue);
    expect(out(r).join(), contains('127.0.0.1'));
    expect(scanPorts, isNotEmpty);
    final line = text(scanPortLine(scanPorts.first));
    expect(line, contains('22/tcp'));
    expect(line, contains('TERBUKA'));
    expect(text(scanPortLine(scanPorts.firstWhere((p) => !p.open))), contains('tertutup'));
    expect(text(scanDoneLine), contains('pindai selesai'));
  });

  test('map zoom in/out mengembalikan delta dan teks zoom baru', () {
    final inn = run('map zoom in');
    expect(inn.zoomDelta, closeTo(0.3, 1e-9));
    expect(out(inn).last, '[MAP] zoom in → 1,3×');

    final outt = run('map zoom out', zoom: 1);
    expect(outt.zoomDelta, closeTo(-0.3, 1e-9));
    expect(out(outt).last, '[MAP] zoom out → 0,7×');
  });

  test('teks zoom dibatasi 0,6–3,0', () {
    expect(out(run('map zoom in', zoom: 3.0)).last, contains('3,0×'));
    expect(out(run('map zoom out', zoom: 0.6)).last, contains('0,6×'));
  });

  test('map dengan argumen salah menampilkan cara pakai', () {
    for (final c in ['map', 'map zoom', 'map zoom sideways', 'map pan']) {
      final r = run(c);
      expect(r.zoomDelta, isNull, reason: c);
      expect(out(r).last, contains('map zoom out'), reason: c);
    }
  });

  test('shell (dan alias linux) meminta pindah ke shell Linux', () {
    for (final c in ['shell', 'linux']) {
      final r = run(c);
      expect(r.openLinuxShell, isTrue, reason: c);
      expect(out(r).join(), contains('shell Linux'), reason: c);
    }
    expect(run('status').openLinuxShell, isFalse);
  });

  test('engine memakai baris yang disuntikkan, atau pesan bila belum ada', () {
    expect(out(run('engine')).join(), contains('belum tersedia'));
    final r = runCommand('engine',
        stats: stats, zoom: 1, engine: [[Seg('proot      : ADA', P.green)]]);
    expect(out(r).join('\n'), contains('proot      : ADA'));
  });

  test('about dan whoami', () {
    expect(out(run('about')).join(), contains('dashboard pemantauan ancaman siber'));
    expect(out(run('whoami')).join(), contains('LEVEL 5'));
  });

  test('perintah tak dikenal memberi petunjuk help', () {
    final r = run('rm -rf /');
    expect(out(r)[1], 'perintah tidak dikenal: rm');
    expect(out(r)[2], contains('help'));
  });

  test('spasi berlebih di sekitar perintah ditoleransi', () {
    expect(run('  map   zoom   in  ').zoomDelta, isNotNull);
  });
}
