import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:frost_theme/launcher/apps_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('toggleDesktop: maksimal ${AppsRepository.maxDesktop}, bisa dilepas', () {
    SharedPreferences.setMockInitialValues({});
    final r = AppsRepository.instance;
    r.desktop.clear();
    expect(r.toggleDesktop('a'), isTrue);
    expect(r.toggleDesktop('b'), isTrue);
    expect(r.toggleDesktop('c'), isTrue);
    expect(r.toggleDesktop('d'), isFalse);
    expect(r.isDesktop('a'), isTrue);
    expect(r.isDesktop('d'), isFalse);
    expect(r.toggleDesktop('a'), isTrue);
    expect(r.isDesktop('a'), isFalse);
    r.desktop.clear();
  });
}
