import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/terminal/termux_env.dart';

void main() {
  group('TermuxEnv.shellArgs', () {
    final args = TermuxEnv.shellArgs({
      'rootfs': '/skel',
      'prefix': '/data/app/termux-env/prefix',
      'home': '/data/app/termux-env/home',
      'cache': '/data/app/termux-env/cache',
    });

    test('meng-bind prefix ke path asli Termux', () {
      expect(
        args,
        contains(
            '/data/app/termux-env/prefix:/data/data/com.termux/files/usr'),
      );
      expect(
        args,
        contains(
            '/data/app/termux-env/home:/data/data/com.termux/files/home'),
      );
      expect(
        args,
        contains('/data/app/termux-env/cache:/data/data/com.termux/cache'),
      );
      expect(args, containsAllInOrder(['-r', '/skel']));
    });

    test('TIDAK memakai -0 (root semu): pkg menolak jalan sebagai root', () {
      expect(args, isNot(contains('-0')));
    });

    test('env mengarah ke prefix guest dan termux-exec terpasang', () {
      expect(args, contains('PREFIX=/data/data/com.termux/files/usr'));
      expect(
          args, contains('TERMUX_PREFIX=/data/data/com.termux/files/usr'));
      expect(
        args,
        contains(
            'LD_PRELOAD=/data/data/com.termux/files/usr/lib/libtermux-exec-ld-preload.so'),
      );
      expect(args, contains('PATH=/data/data/com.termux/files/usr/bin:/data/data/com.termux/files/usr/bin/applets'));
      expect(args.indexOf('-i'), greaterThan(0)); // env -i: PATH Android bersih
      expect(args.sublist(args.length - 2),
          ['/data/data/com.termux/files/usr/bin/bash', '-l']);
    });

    test('working directory adalah home Termux', () {
      final w = args.indexOf('-w');
      expect(w, greaterThanOrEqualTo(0));
      expect(args[w + 1], '/data/data/com.termux/files/home');
    });
  });
}
