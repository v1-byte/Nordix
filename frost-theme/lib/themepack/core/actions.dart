import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/beranda.dart' show HomePage;
import '../../auth/nordix_pages.dart' show LoginPage, openShell;

import '../screens/app_drawer.dart';
import '../screens/notifications.dart';
import '../screens/screensaver.dart';
import 'native.dart';
import 'skin.dart';
import 'state.dart';

const themeNames = ['Neumorphic Putih', 'LED Digital', 'Jelly Pastel'];

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}

/// Buka aplikasi milik sebuah pintasan.
Future<void> openSlot(BuildContext context, String slot) async {
  // Ikon terminal di semua tema membuka S-Terminal Nordix.
  if (slot == 'terminal') return openShell(context);
  final package = settings.shortcuts[slot];
  final ok = package != null ? await Native.openApp(package) : await Native.open(slot);
  if (!ok && context.mounted) {
    toast(context, 'Aplikasi belum ada. Tekan lama ikonnya untuk memilih aplikasi lain.');
  }
}

/// Tekan lama: ganti aplikasi yang dibuka pintasan.
Future<void> assignSlot(BuildContext context, String slot) async {
  if (slot == 'terminal') return;
  final package = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => const AppDrawer(pick: true)),
  );
  if (package != null) settings.update(() => settings.shortcuts[slot] = package);
}

void openDrawer(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AppDrawer()));
}

void openNotifications(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
}

/// Ikon profil di semua tema = login Nordix (atau Beranda bila sudah masuk).
Future<void> openProfile(BuildContext context) async {
  final p = await SharedPreferences.getInstance();
  final name = p.getString('user');
  if (!context.mounted) return;
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => name == null ? const LoginPage() : HomePage(name: name, email: p.getString('email') ?? ''),
  ));
}

/// Menu utama: tema, semua aplikasi, screensaver, profil.
void pickTheme(BuildContext context) {
  final k = skin;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: k.bg,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      Widget item(IconData icon, String label, VoidCallback action, {bool on = false}) {
        return InkWell(
          onTap: () {
            Navigator.pop(sheet);
            action();
          },
          child: Column(
            children: [
              Tile(child: Icon(icon, size: 30, color: on ? k.accent : k.ink.withOpacity(.6))),
              const SizedBox(height: 8),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: k.ink)),
            ],
          ),
        );
      }

      const icons = [Icons.watch_later, Icons.memory, Icons.bubble_chart];
      return SafeArea(
        child: GridView.count(
          shrinkWrap: true,
          crossAxisCount: 3,
          childAspectRatio: 1.1,
          padding: const EdgeInsets.all(12),
          children: [
            for (var i = 0; i < themeNames.length; i++)
              item(icons[i], themeNames[i], () => settings.update(() => settings.theme = i),
                  on: i == settings.theme),
            item(Icons.home, 'Nordix', () => Navigator.of(context).pop()),
            item(Icons.apps, 'Aplikasi', () => openDrawer(context)),
            item(Icons.nightlight_round, 'Screensaver', () => saverOn.value = true),
            item(Icons.notifications, 'Notifikasi', () => openNotifications(context)),
            item(Icons.person, 'Profil', () => openProfile(context)),
            item(Icons.wifi, 'Wi-Fi', () => Native.open('wifi')),
            item(Icons.bluetooth, 'Bluetooth', () => Native.open('bluetooth')),
            item(Icons.flashlight_on, 'Senter', () => Native.open('torch')),
          ],
        ),
      );
    },
  );
}
