// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables
// (warna P mengikuti tema aktif sehingga tidak bisa const)
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/native_bridge.dart';
import '../../core/system_stats.dart';
import '../core/palette.dart';
import '../../terminal/engine_status.dart';
import '../../terminal/native_actions.dart';
import '../../terminal/tool_runner.dart';
import '../state/auto_ping.dart';
import '../data/frost_data_source.dart';
import '../data/models.dart' show LogLevel;
import '../data/port_probe.dart';
import '../data/speed_test.dart';
import '../state/rekam.dart';
import '../core/responsive.dart';
import '../core/terminal_engine.dart';
import '../state/prefs.dart';
import '../state/providers.dart';
import 'signal_command.dart';
import '../state/ui_state.dart';
import 'terminal_fx.dart';

class TermLine {
  final int id;
  final List<Seg> segs;
  TermLine(this.id, this.segs);
}

const _quick = [
  'help', 'status', 'scan', 'engine', 'vnc', 'desktop', 'ssh',
  'sys', 'shell', 'sinyal', 'sinyal arah', 'sinyal rekam', 'sinyal stop',
  'sinyal ekspor csv', 'speedtest', 'install-rootfs', 'about', 'clear',
];

/// Terminal tidak menerima data lewat konstruktor: ia membaca potret terkini
/// saat perintah dijalankan (`ref.read`), jadi tidak dibangun ulang tiap tick.
class SecOpsConsole extends ConsumerStatefulWidget {
  const SecOpsConsole({super.key});

  @override
  ConsumerState<SecOpsConsole> createState() => _SecOpsConsoleState();
}

class _SecOpsConsoleState extends ConsumerState<SecOpsConsole> {
  static const _maxLines = 500; // batas baris konsol (dulu 120)
  int _id = 0;
  late List<TermLine> _lines;
  List<List<Seg>> _proc = []; // keluaran proses (pindai, engine, pemasangan)
  final _input = CommandController(_quick.toSet());
  final _typed = <int>{}; // baris yang sudah selesai diketik
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _timers = <Timer>[];
  bool _busy = false;
  ToolRun? _tool; // alat yang sedang berjalan
  late final _sinyal = PerintahSinyal(ref, _addProc);
  UjiCepat? _uji;
  bool _menu = false; // daftar perintah dibuka/dilipat
  int _hIdx = -1; // posisi di riwayat saat menelusuri dengan panah; -1 = bukan menelusuri
  String _draft = '';

  TermLine _l(List<Seg> s) => TermLine(++_id, s);

  @override
  void initState() {
    super.initState();
    _lines = [
      _l([
        Seg('AEGIS — ketik ', P.ink),
        Seg('help', P.cyan),
        Seg(' untuk perintah', P.ink),
      ]),
      _l([
        Seg('[OK] ', P.green),
        Seg('firewall aktif • enkripsi AES-256 • channel aman', P.ink),
      ]),
    ];
  }

  @override
  void dispose() {
    _tool?.stop();
    _sinyal.tutup();
    _uji?.batal();
    for (final t in _timers) {
      t.cancel();
    }
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _add(List<TermLine> more) {
    if (!mounted) return;
    setState(() {
      _lines = [..._lines.length > _maxLines ? _lines.sublist(_lines.length - _maxLines) : _lines, ...more];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _addProc(List<List<Seg>> more) {
    if (!mounted) return;
    setState(() {
      final all = [..._proc, ...more];
      _proc = all.length > _maxLines ? all.sublist(all.length - _maxLines) : all;
    });
  }

  Future<void> _runTool(String name) async {
    if (name == 'ping') {
      _togglePing(!ref.read(autoPingProvider).on);
      return;
    }
    if (_busy) return;
    final run = ToolRun();
    setState(() {
      _busy = true;
      _tool = run;
    });
    _addProc([
      [Seg('\$ ${linuxTools[name]}', P.cyan)]
    ]);
    try {
      final code = await run.start(linuxTools[name]!, (l) => _addProc([[Seg(l, P.ink)]]));
      _addProc([
        [
          code == 0
              ? Seg('[OK] $name selesai', P.green)
              : Seg(code == null ? '[STOP] $name dihentikan / lewat 15 detik' : '[ERR] $name kode $code',
                  P.red)
        ]
      ]);
    } catch (e) {
      _addProc([
        [Seg('[ERR] ', P.red), Seg('$e', P.ink)]
      ]);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _tool = null;
        });
      }
    }
  }

  void _togglePing(bool on) {
    final ping = ref.read(autoPingProvider.notifier);
    on ? ping.start() : ping.stop();
    _addProc([
      [Seg(on ? '[OK] auto ping $pingHost berjalan' : '[STOP] auto ping dihentikan', P.green)]
    ]);
  }

  void _run(String raw) {
    final cmd = raw.trim().toLowerCase();
    if (cmd == 'ping' || cmd == 'system ping') return _togglePing(true);
    if (cmd == 'ping stop') return _togglePing(false);
    final res = runCommand(
      raw,
      stats: ref.read(snapshotProvider).stats,
      zoom: ref.read(mapViewProvider).zoom,
      device: deviceStatusLines(SystemStatsService.instance.last),
      engine: engineStatusLines(EngineMonitor.instance.last),
    );
    if (res.clear) {
      setState(() {
        _lines = [];
        _proc = [];
      });
      return;
    }
    if (res.zoomDelta != null) {
      ref.read(mapViewProvider.notifier).zoomBy(res.zoomDelta!);
    }
    _add([for (final l in res.lines) _l(l)]);
    if (res.serverUrl != null) _setServer(res.serverUrl!);
    if (res.startScan) _startScan();
    final kata = cmd.split(RegExp(r'\s+')).first;
    if (kata == 'sinyal') _runSinyal(raw);
    if (kata == 'speedtest') _runSpeed();
    if (kata == 'run') _runShell(raw.trim().substring(3).trim());
    if (res.openLinuxShell) ref.read(hubViewProvider.notifier).set(SHubView.linux);
    if (res.nativeAction != null) _runNative(res.nativeAction!);
  }

  Future<void> _runSpeed() async {
    final uji = _uji = UjiCepat();
    setState(() => _busy = true);
    _addProc([
      [Seg('[SPEED] ', P.cyan), Seg('menguji ke Cloudflare ... (speedtest stop untuk batal)', P.ink)]
    ]);
    try {
      await uji.jalankan((nama, nilai) => _addProc([
            [Seg('  ${nama.padRight(7)}: ', P.dim), Seg(nilai, P.cyan)]
          ]));
      _addProc([
        [Seg(uji.dibatalkan ? '[STOP] speedtest dibatalkan' : '[OK] speedtest selesai', P.green)]
      ]);
    } catch (e) {
      _addProc([
        [Seg('[ERR] ', P.red), Seg('speedtest gagal: $e', P.ink)]
      ]);
    } finally {
      _uji = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Perintah bebas di shell Alpine (proot), dibatasi 60 detik.
  Future<void> _runShell(String perintah) async {
    if (perintah.isEmpty) {
      _addProc([
        [Seg('pakai: ', P.dim), Seg('run ls -la', P.orange)]
      ]);
      return;
    }
    final run = ToolRun();
    setState(() {
      _busy = true;
      _tool = run;
    });
    try {
      final code = await run.start(perintah, (l) => _addProc([[Seg(l, P.ink)]]),
          limit: const Duration(seconds: 60));
      _addProc([
        [
          code == 0
              ? Seg('[OK] selesai', P.green)
              : Seg(code == null ? '[STOP] dihentikan / lewat 60 detik' : '[ERR] kode $code', P.red)
        ]
      ]);
    } catch (e) {
      _addProc([
        [Seg('[ERR] ', P.red), Seg('$e', P.ink)]
      ]);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _tool = null;
        });
      }
    }
  }

  Future<void> _runSinyal(String raw) async {
    setState(() => _busy = true);
    await _sinyal.jalankan(raw);
    if (mounted) setState(() => _busy = false);
  }

  /// Simpan alamat server lalu buat ulang sumber data agar langsung dipakai.
  void _setServer(String url) {
    final prefs = ref.read(sharedPrefsProvider);
    url.isEmpty ? prefs?.remove(serverUrlKey) : prefs?.setString(serverUrlKey, url);
    ref.invalidate(dataSourceProvider);
  }

  Future<void> _runNative(String action) async {
    setState(() => _busy = true);
    try {
      final msg = await runNativeAction(action);
      await EngineMonitor.instance.refresh();
      final status = engineStatusLines(EngineMonitor.instance.last);
      _addProc([
        ([Seg('[OK] ', P.green), Seg(firstLine(msg), P.ink)]),
        for (final line in status) line,
      ]);
    } catch (e) {
      final lines = NativeBridge.errText(e).split('\n').where((l) => l.trim().isNotEmpty).toList();
      FrostEvents.instance.emit(LogLevel.blokir, 'Engine: $action gagal');
      _addProc([
        for (var i = 0; i < lines.length; i++)
          ([Seg(i == 0 ? '[ERR] ' : '      ', P.red), Seg(lines[i], P.ink)]),
      ]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pindai nyata (soket TCP ke perangkat ini); hasil ditampilkan satu per satu.
  Future<void> _startScan() async {
    setState(() => _busy = true);
    final List<ScanPort> ports;
    try {
      ports = await realScan();
    } catch (e) {
      _addProc([([Seg('[ERR] ', P.red), Seg('pindai gagal: ${NativeBridge.errText(e)}', P.ink)])]);
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (!mounted) return;
    for (var i = 0; i < ports.length; i++) {
      _timers.add(Timer(Duration(milliseconds: 320 * (i + 1)), () {
        if (ports[i].open) ref.read(dataSourceProvider).scanStep();
        _addProc([scanPortLine(ports[i])]);
      }));
    }
    _timers.add(Timer(Duration(milliseconds: 320 * (ports.length + 1)), () {
      _addProc([scanDoneLine]);
      FrostEvents.instance.emit(
          ports.any((p) => p.open) ? LogLevel.waspada : LogLevel.aman,
          'Scan 127.0.0.1: ${ports.where((p) => p.open).length}/${ports.length} port terbuka');
      if (mounted) setState(() => _busy = false);
    }));
  }

  void _setInput(String t) {
    _input.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  /// Panah atas/bawah (papan ketik fisik) menelusuri riwayat perintah.
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final up = e.logicalKey == LogicalKeyboardKey.arrowUp;
    final down = e.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!up && !down) return KeyEventResult.ignored;
    final h = ref.read(terminalHistoryProvider);
    if (h.isEmpty) return KeyEventResult.handled;
    if (_hIdx == -1) {
      if (down) return KeyEventResult.handled;
      _draft = _input.text;
      _hIdx = h.length;
    }
    _hIdx = (_hIdx + (up ? -1 : 1)).clamp(0, h.length).toInt();
    if (_hIdx >= h.length) {
      _hIdx = -1;
      _setInput(_draft);
    } else {
      _setInput(h[_hIdx]);
    }
    return KeyEventResult.handled;
  }

  /// Salin seluruh isi konsol (teks polos) ke papan klip.
  Future<void> _copyAll() async {
    final text = [..._lines.map((l) => l.segs), ..._proc]
        .map((l) => l.map((s) => s.t).join())
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Isi konsol disalin', style: mono(11.5)), duration: const Duration(seconds: 2)));
  }

  Future<void> _showHistory() async {
    final items = ref.read(terminalHistoryProvider).reversed.toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: P.panel,
      isScrollControlled: true,
      builder: (_) => _HistorySheet(
        items: items,
        onClear: () => ref.read(terminalHistoryProvider.notifier).clear(),
      ),
    );
    if (picked != null && mounted) {
      _setInput(picked);
      _focus.requestFocus();
    }
  }

  void _submit(String v) {
    // "sinyal stop" harus bisa dijalankan saat sapuan sedang berjalan.
    final henti = v.trim().toLowerCase();
    if (henti == 'sinyal stop' || henti == 'speedtest stop' || henti == 'run stop') {
      if (henti == 'sinyal stop') _sinyal.berhenti();
      if (henti == 'speedtest stop') _uji?.batal();
      if (henti == 'run stop') _tool?.stop();
      _input.clear();
      return;
    }
    if (_busy) return;
    // Alamat server berisi token: jangan disimpan di riwayat.
    final isServerCommand =
        RegExp(r'^\s*(server|sinyal\s+kunci)(?:\s|$)', caseSensitive: false).hasMatch(v);
    if (!isServerCommand) {
      ref.read(terminalHistoryProvider.notifier).add(v);
    }
    _hIdx = -1;
    _input.clear();
    _run(v);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    // Tiap balasan ping ditulis ke konsol.
    ref.listen(autoPingProvider, (old, p) {
      if (!p.on || p.sent == 0 || p.sent == old?.sent) return;
      _addProc([
        [Seg(p.label, p.ms == null ? P.red : P.ink)]
      ]);
    });
    // Laporan rekaman tiap 5 titik.
    ref.listen(rekamProvider, (old, r) {
      final n = r.titik.length;
      if (n == 0 || n == old?.titik.length || n % 5 != 0) return;
      _addProc([
        [Seg('[REKAM] ', P.cyan), Seg('$n titik, terakhir ${r.titik.last.dbm} dBm', P.ink)]
      ]);
    });
    final scale = textScaleOf(context);
    final screenH = MediaQuery.sizeOf(context).height;
    // Minimal 208 px (teks 100%); di layar tinggi memakai ~36% tinggi layar, tumbuh sesuai skala teks,
    // tapi tidak melebihi 60% layar.
    final base = max(208.0, screenH * .36);
    final termH = (base * (scale < 1 ? 1 : scale)).clamp(208.0, max(208.0, screenH * .6)).toDouble();
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: () => _focus.requestFocus(),
          child: Container(
            height: termH,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Color.lerp(P.bg, Colors.black, .4), // sama dengan terminal shell
              border: Border.all(color: _busy ? P.orange : P.cyan.withOpacity(.55)),
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                    color: (_busy ? P.orange : P.cyan).withOpacity(.3), blurRadius: 14),
              ],
            ),
            child: CustomPaint(
              foregroundPainter: ScanlinePainter(),
              child: Column(children: [
                TerminalBar(busy: _busy),
                Expanded(
                  child: ListView(
              controller: _scroll,
              padding: EdgeInsets.zero,
              children: [
                for (final line in _lines)
                  TypedLine(
                    key: ValueKey(line.id),
                    segs: highlight(line.segs),
                    style: (c) => mono(12.5, color: c, h: 1.5),
                    animate: !_typed.contains(line.id),
                    onDone: () => _typed.add(line.id),
                  ),
                Row(children: [
                  Text.rich(TextSpan(children: [
                    for (final s in terminalPrompt)
                      TextSpan(text: s.t, style: mono(12.5, color: s.c, h: 1.5)),
                  ])),
                  Expanded(
                    child: Focus(
                      onKeyEvent: _onKey,
                      child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      readOnly: false,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.none,
                      cursorColor: P.orange,
                      onSubmitted: _submit,
                      style: mono(12.5, color: Colors.white),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: _busy ? 'sedang berjalan…' : 'ketik perintah…',
                        hintStyle: mono(12.5, color: P.faint),
                      ),
                    ),
                    ),
                  ),
                ]),
              ],
            ),
                ),
                if (_proc.isNotEmpty || _busy)
                  ProcessPanel(lines: _proc, busy: _busy, maxBody: termH - 130),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _menu = !_menu),
              icon: Icon(_menu ? Icons.expand_less : Icons.expand_more, size: 18),
              label: Text('perintah', style: mono(11, color: P.cyan, w: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: P.cyan,
                side: BorderSide(color: P.cyan.withOpacity(.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _tool != null
                ? _tool!.stop
                : _busy
                ? null
                : () {
                    if (_input.text.trim().isNotEmpty) {
                      _submit(_input.text);
                    } else {
                      _focus.requestFocus();
                    }
                  },
            icon: Icon(_tool != null ? Icons.stop : Icons.keyboard_return, size: 18),
            label: Text(_tool != null ? 'BERHENTI' : _busy ? 'proses…' : 'ENTER',
                style: mono(11, color: Colors.black, w: FontWeight.w800)),
            style: FilledButton.styleFrom(
              backgroundColor: P.orange,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
            ),
          ),
        ]),
        if (_menu) const SizedBox(height: 6),
        if (_menu)
          Wrap(spacing: 6, children: [
            for (final name in linuxTools.keys)
              ActionChip(
                label: Text(name, style: mono(10, color: P.green, w: FontWeight.w700)),
                tooltip: linuxTools[name],
                backgroundColor: P.panel,
                side: BorderSide(color: P.green.withOpacity(.5)),
                onPressed: _busy ? null : () => _runTool(name),
              ),
          ]),
        if (_menu) Wrap(spacing: 4, runSpacing: 4, children: [
          Semantics(
            button: true,
            label: 'Buka riwayat perintah',
            excludeSemantics: true,
            onTap: _showHistory,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _showHistory,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: P.orange.withOpacity(.07),
                      border: Border.all(color: P.orange.withOpacity(.5)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.history, size: 14, color: P.orange),
                      const SizedBox(width: 6),
                      Text('riwayat', style: mono(10, color: P.orange, w: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Salin isi konsol',
            excludeSemantics: true,
            onTap: _copyAll,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _copyAll,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: P.green.withOpacity(.07),
                      border: Border.all(color: P.green.withOpacity(.45)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.copy, size: 14, color: P.green),
                      const SizedBox(width: 6),
                      Text('salin', style: mono(10, color: P.green, w: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          for (final c in _quick)
            Opacity(
              opacity: _busy && c != 'sinyal stop' ? .4 : 1,
              child: Semantics(
                button: true,
                enabled: !_busy || c == 'sinyal stop',
                label: 'Jalankan perintah $c',
                excludeSemantics: true,
                onTap: _busy && c != 'sinyal stop' ? null : () => _submit(c),
                child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _busy && c != 'sinyal stop' ? null : () => _submit(c),
                // area sentuh minimal 40 px, chip visual ringkas di tengah
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: P.cyan.withOpacity(.07),
                        border: Border.all(color: P.cyan.withOpacity(.45)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('\$ $c', style: mono(10, color: P.cyan, w: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// Daftar riwayat perintah (terbaru di atas). Ketuk satu untuk mengisinya ke input.
class _HistorySheet extends StatelessWidget {
  final List<String> items;
  final VoidCallback onClear;
  const _HistorySheet({required this.items, required this.onClear});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('RIWAYAT PERINTAH',
                        style: cond(15, w: FontWeight.w600, ls: 1.5)),
                  ),
                ),
                TextButton(
                  onPressed: items.isEmpty
                      ? null
                      : () {
                          onClear();
                          Navigator.of(context).pop();
                        },
                  child: Text('Hapus semua', style: mono(11, color: P.orange)),
                ),
              ]),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Belum ada riwayat.', style: mono(12, color: P.dim)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (_, i) => InkWell(
                    onTap: () => Navigator.of(context).pop(items[i]),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text('\$ ${items[i]}', style: mono(12.5, color: P.cyan)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
