import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/native.dart';
import '../core/skin.dart';

class _App {
  _App(Map<Object?, Object?> map)
      : package = map['package'] as String,
        label = map['label'] as String,
        icon = map['icon'] as Uint8List,
        profile = map['profile'] as String?,
        isCurrentProfile = map['isCurrentProfile'] as bool? ?? true;
  final String package, label;
  final Uint8List icon;
  final String? profile;
  final bool isCurrentProfile;
}

/// Daftar semua aplikasi. Dengan [pick] = true, mengembalikan nama paket
/// yang dipilih (untuk mengganti pintasan).
class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key, this.pick = false});
  final bool pick;

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  static List<_App> _cache = [];
  String _query = '';
  bool _loading = _cache.isEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await Native.apps();
    if (!mounted) return;
    setState(() {
      if (raw != null) {
        _cache = [for (final item in raw) _App(item as Map<Object?, Object?>)];
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
    final apps = _cache
        .where((a) => (!widget.pick || a.isCurrentProfile) && a.label.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      backgroundColor: skin.bg,
      appBar: AppBar(
        backgroundColor: skin.bg,
        foregroundColor: skin.ink,
        title: TextField(
          style: TextStyle(color: skin.ink),
          cursorColor: skin.accent,
          decoration: InputDecoration(
            hintText: widget.pick ? 'Pilih aplikasi…' : 'Cari aplikasi…',
            hintStyle: TextStyle(color: skin.ink.withOpacity(.5)),
            border: InputBorder.none,
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: .75,
              ),
              itemCount: apps.length,
              itemBuilder: (context, i) {
                final app = apps[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (widget.pick) {
                      Navigator.pop(context, app.package);
                    } else {
                      Native.openApp(app.package, profile: app.profile);
                    }
                  },
                  onLongPress: widget.pick ? null : () => Native.appInfo(app.package, profile: app.profile),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      Tile(size: 58, child: maskedIcon(app.icon)),
                      const SizedBox(height: 6),
                      Text(
                        app.isCurrentProfile ? app.label : '${app.label}\nProfil kloning',
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: skin.ink),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
