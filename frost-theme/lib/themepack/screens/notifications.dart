import 'dart:async';

import 'package:flutter/material.dart';

import '../core/actions.dart';
import '../core/native.dart';
import '../core/skin.dart';
import '../core/state.dart';
import '../widgets/common.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationState();
}

class _NotificationState extends State<NotificationScreen> {
  List<Map<Object?, Object?>>? _items; // null = akses belum aktif
  bool _loaded = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _load());
  }

  Future<void> _load() async {
    final raw = await Native.notifs();
    if (!mounted) return;
    setState(() {
      _items = raw?.cast<Map<Object?, Object?>>().toList();
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = skin;
    final items = _items;
    final ink = TextStyle(color: k.ink);
    Widget body;
    if (!_loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Aktifkan akses notifikasi untuk Theme Pack.',
                textAlign: TextAlign.center, style: ink),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: () => Native.open('notifAccess'), child: const Text('Buka pengaturan')),
          ]),
        ),
      );
    } else if (items.isEmpty) {
      body = Center(child: Text('Tidak ada notifikasi', style: ink));
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final n = items[i];
          final key = n['key'] as String;
          final time = DateTime.fromMillisecondsSinceEpoch(n['time'] as int);
          final title = n['title'] as String;
          return Dismissible(
            key: ValueKey(key),
            direction: n['clearable'] == true
                ? DismissDirection.horizontal
                : DismissDirection.none,
            onDismissed: (_) {
              setState(() => items.removeAt(i));
              Native.notifDismiss(key);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: k.tile),
                borderRadius: BorderRadius.circular(18),
                boxShadow: k.shadows,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: SizedBox(
                    width: 40,
                    height: 40,
                    child: AppIcon(n['package'] as String,
                        fallback: Icon(Icons.notifications, color: k.ink)),
                  ),
                  title: Text(title.isEmpty ? n['app'] as String : title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: ink),
                  subtitle: Text(
                      '${n['app']} · ${two(time.hour)}:${two(time.minute)}\n${n['text']}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: ink),
                  onTap: () async {
                    final ok = await Native.notifOpen(key);
                    if (!ok && context.mounted) toast(context, 'Notifikasi ini tidak bisa dibuka');
                  },
                ),
              ),
            ),
          );
        },
      );
    }
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        backgroundColor: k.bg,
        foregroundColor: k.ink,
        title: const Text('Notifikasi'),
        actions: [
          IconButton(
            icon: const Icon(Icons.clear_all),
            tooltip: 'Hapus semua',
            onPressed: () async {
              await Native.notifClear();
              await _load();
            },
          ),
        ],
      ),
      body: body,
    );
  }
}
