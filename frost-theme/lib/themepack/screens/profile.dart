import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/state.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with WidgetsBindingObserver {
  final _name = TextEditingController(text: settings.name);
  final _city = TextEditingController(text: settings.city);
  final _quote = TextEditingController(text: settings.quote);
  DateTime _birth = settings.birth;
  bool _isHome = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkHome();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkHome();
  }

  Future<void> _checkHome() async {
    final value = await Native.isDefaultHome();
    if (mounted) setState(() => _isHome = value);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    _city.dispose();
    _quote.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final value = await showDatePicker(
      context: context,
      initialDate: _birth,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (value != null && mounted) setState(() => _birth = value);
  }

  Future<void> _save() async {
    settings.update(() {
      settings.name = _name.text.trim();
      settings.birth = _birth;
      settings.quote = _quote.text.trim();
    });
    final city = _city.text.trim();
    var found = true;
    if (city.isNotEmpty && city != settings.city) found = await setCity(city);
    if (!mounted) return;
    toast(context, found ? 'Tersimpan' : 'Kota tidak ditemukan atau tidak ada internet');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil & pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const CircleAvatar(radius: 44, child: Icon(Icons.person, size: 48)),
          const SizedBox(height: 20),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama')),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tanggal lahir'),
            subtitle: Text('${ymd(_birth)} · ${zodiac(_birth)}'),
            trailing: const Icon(Icons.calendar_month),
            onTap: _pickBirth,
          ),
          TextField(controller: _city, decoration: const InputDecoration(labelText: 'Kota (cuaca)')),
          TextField(controller: _quote, decoration: const InputDecoration(labelText: 'Kutipan')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Simpan')),
          const Divider(height: 36),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(_isHome ? Icons.check_circle : Icons.home_outlined),
            title: Text(_isHome ? 'Sudah jadi layar utama' : 'Jadikan layar utama'),
            subtitle: const Text('Pilih "Theme Pack" di pengaturan Android'),
            onTap: () => Native.open('homeSettings'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.nightlight_round),
            title: const Text('Screensaver sistem'),
            subtitle: const Text('Pilih "Theme Pack" di pengaturan Android'),
            onTap: () => Native.open('dream'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.restart_alt),
            title: const Text('Kembalikan pintasan bawaan'),
            onTap: () {
              settings.update(() => settings.shortcuts = {});
              toast(context, 'Pintasan dikembalikan');
            },
          ),
        ],
      ),
    );
  }
}
