import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/beranda.dart' show HomePage;
import 'auth/nordix_pages.dart' show LoginPage;

import 'secops/secops_bootstrap.dart';
import 'settings/power_menu.dart';
import 'settings/settings_page.dart';
import 'terminal/dragon_icon.dart';
import 'theme/nordix_theme.dart';
import 'terminal/terminal_hub.dart';
import 'secops/core/palette.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Font, cache tile, preferensi & notifikasi untuk modul SEC-OPS.
  final container = await bootstrapSecOps();
  final prefs = await SharedPreferences.getInstance();
  await muatTema();
  final name = prefs.getString('user');
  final Widget home = name == null ? const LoginPage() : HomePage(name: name, email: prefs.getString('email') ?? '');
  runApp(UncontrolledProviderScope(container: container, child: FrostThemeApp(home: home)));
}

class FrostThemeApp extends StatelessWidget {
  const FrostThemeApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Frost Theme',
        navigatorKey: navigatorKey,
        builder: (_, child) => TileListener(child: child!),
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: P.cyan, brightness: Brightness.dark),
          scaffoldBackgroundColor: P.bg,
        ),
        home: home,
      );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0, this.initialCommand});

  final int initialIndex;

  /// Perintah yang langsung dijalankan di shell Linux (pintasan Beranda).
  final String? initialCommand;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _index = widget.initialIndex;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: IndexedStack(
            index: _index,
            children: [TerminalHub(initialCommand: widget.initialCommand), const SettingsPage()],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: DragonIcon(), label: 'AEGIS'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Pengaturan'),
          ],
        ),
      );
}
