import 'package:flutter_test/flutter_test.dart';
import 'package:frost_theme/terminal/tool_runner.dart';

void main() {
  test('toolArgs menjalankan satu perintah, bukan shell login', () {
    final a = toolArgs({'rootfs': '/r', 'tmp': '/t'}, 'df -h');
    expect(a.first, '--kill-on-exit');
    expect(a.sublist(a.length - 3), ['/bin/sh', '-c', 'df -h']);
    expect(a, isNot(contains('-l')));
  });
}
