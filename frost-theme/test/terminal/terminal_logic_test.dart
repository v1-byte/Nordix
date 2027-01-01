import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/core/native_bridge.dart';
import 'package:frost_theme/terminal/key_input.dart';
import 'package:frost_theme/terminal/linux_env.dart';
import 'package:frost_theme/terminal/native_actions.dart';

void main() {
  group('applyModifiers', () {
    test('tanpa pengubah teks tidak berubah', () {
      expect(applyModifiers('a', ctrl: false, alt: false), 'a');
    });
    test('Ctrl+huruf menjadi kode kontrol (huruf besar/kecil sama)', () {
      expect(applyModifiers('c', ctrl: true, alt: false), '\x03');
      expect(applyModifiers('C', ctrl: true, alt: false), '\x03');
      expect(applyModifiers('d', ctrl: true, alt: false), '\x04');
      expect(applyModifiers('[', ctrl: true, alt: false), '\x1b');
    });
    test('Ctrl+Spasi mengirim NUL', () {
      expect(applyModifiers(' ', ctrl: true, alt: false), '\x00');
    });
    test('Alt memberi awalan ESC; Ctrl+Alt menggabungkan keduanya', () {
      expect(applyModifiers('x', ctrl: false, alt: true), '\x1bx');
      expect(applyModifiers('x', ctrl: true, alt: true), '\x1b\x18');
    });
    test('Ctrl diabaikan untuk urutan panjang (mis. panah) dan karakter non-ASCII kontrol', () {
      expect(applyModifiers('\x1b[A', ctrl: true, alt: false), '\x1b[A');
      expect(applyModifiers('1', ctrl: true, alt: false), '1');
    });
  });

  group('LinuxEnv.shellArgs', () {
    final args = LinuxEnv.shellArgs({'rootfs': '/r', 'tmp': '/t'});
    test('memasang rootfs, jembatan forge, dan env bersih', () {
      expect(args, containsAllInOrder(['-r', '/r']));
      expect(args, contains('/t/forge-bridge:/forge-bridge'));
      expect(args, containsAll(['HOME=/root', 'USER=root', 'TMPDIR=/tmp', 'TERM=xterm-256color', 'LANG=C.UTF-8']));
      expect(args.indexOf('-i'), greaterThan(0)); // env -i
      expect(args.sublist(args.length - 2), ['/bin/sh', '-l']);
    });
    test('PATH di dalam rootfs tidak memuat jalur Android', () {
      final path = args.firstWhere((a) => a.startsWith('PATH='));
      expect(path, isNot(contains('/system')));
      expect(path, contains('/usr/bin'));
    });
  });

  group('native actions', () {
    test('firstLine mengambil baris pertama dan memangkas spasi', () {
      expect(firstLine('  OK\nbaris dua'), 'OK');
      expect(firstLine('satu'), 'satu');
      expect(firstLine(''), '');
    });
    test('aksi tidak dikenal gagal, bukan diam-diam sukses', () {
      expect(runNativeAction('hapusSemua'), throwsA(isA<ArgumentError>()));
    });
    test('semua aksi dari konsol terdaftar', () {
      expect(nativeActions, containsAll(['ensureVnc', 'startDesktop', 'ensureSsh', 'installRootfs', 'wipeRootfs']));
    });
    test('errText memakai pesan Kotlin tanpa pembungkus PlatformException', () {
      expect(NativeBridge.errText(PlatformException(code: 'NATIVE_ERROR', message: 'Rootfs belum terpasang.')),
          'Rootfs belum terpasang.');
      expect(NativeBridge.errText(PlatformException(code: 'NATIVE_ERROR')), 'NATIVE_ERROR');
      expect(NativeBridge.errText(StateError('x')), contains('x'));
    });
  });
}
