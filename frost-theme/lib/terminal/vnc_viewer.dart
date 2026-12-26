import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/native_bridge.dart';

/// Penampil VNC bawaan (RFB 3.8, encoding Raw) untuk desktop di 127.0.0.1:5901,
/// sehingga tidak perlu aplikasi viewer lain.
class VncViewer extends StatefulWidget {
  const VncViewer({super.key, required this.password});
  final String password;

  @override
  State<VncViewer> createState() => _VncViewerState();
}

class _VncViewerState extends State<VncViewer> {
  Socket? _socket;
  StreamIterator<Uint8List>? _input;
  Uint8List _chunk = Uint8List(0), _fb = Uint8List(0);
  int _at = 0, _w = 0, _h = 0;
  ui.Image? _image;
  String? _error;
  bool _right = false;
  final _focus = FocusNode();
  final _text = TextEditingController(text: ' ');

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _socket?.destroy();
    _image?.dispose();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<Uint8List> _read(int n) async {
    final out = Uint8List(n);
    var filled = 0;
    while (filled < n) {
      if (_at == _chunk.length) {
        if (!await _input!.moveNext()) throw const SocketException('Sambungan desktop terputus');
        _chunk = _input!.current;
        _at = 0;
      }
      final take = math.min(n - filled, _chunk.length - _at);
      out.setRange(filled, filled + take, _chunk, _at);
      filled += take;
      _at += take;
    }
    return out;
  }

  Future<int> _u32() async => ByteData.sublistView(await _read(4)).getUint32(0);
  void _send(List<int> bytes) => _socket?.add(bytes);
  List<int> _be16(int v) => [v >> 8 & 255, v & 255];

  void _request(int incremental) =>
      _send([3, incremental, 0, 0, 0, 0, ..._be16(_w), ..._be16(_h)]);

  Future<void> _run() async {
    try {
      final socket = await Socket.connect('127.0.0.1', 5901, timeout: const Duration(seconds: 5));
      if (!mounted) {
        socket.destroy();
        return;
      }
      _socket = socket;
      _input = StreamIterator(socket);
      await _read(12);
      _send(ascii.encode('RFB 003.008\n'));
      final types = await _read((await _read(1))[0]);
      if (types.contains(2)) {
        _send([2]);
        _send(await NativeBridge.vncAuth(widget.password, await _read(16)));
      } else if (types.contains(1)) {
        _send([1]);
      } else {
        throw const SocketException('Server menolak sambungan');
      }
      if (await _u32() != 0) {
        throw const SocketException('Password ditolak. Tekan Ensure VNC lalu buka lagi.');
      }
      _send([1]); // shared
      final init = ByteData.sublistView(await _read(24));
      _w = init.getUint16(0);
      _h = init.getUint16(2);
      await _read(init.getUint32(20)); // nama desktop
      // 32 bit, byte berurutan R,G,B,X; hanya encoding Raw.
      _send([0, 0, 0, 0, 32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 0, 8, 16, 0, 0, 0]);
      _send([2, 0, 0, 1, 0, 0, 0, 0]);
      _fb = Uint8List(_w * _h * 4);
      _request(0);
      while (mounted) {
        final type = (await _read(1))[0];
        if (type == 0) {
          await _update();
          _request(1);
        } else if (type == 3) {
          await _read(3); // clipboard server, diabaikan
          await _read(await _u32());
        } else if (type != 2) {
          throw SocketException('Pesan VNC tidak dikenal ($type)');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e is SocketException ? e.message : '$e');
    }
  }

  Future<void> _update() async {
    final head = await _read(3);
    for (var n = head[1] << 8 | head[2]; n > 0; n--) {
      final r = ByteData.sublistView(await _read(12));
      final x = r.getUint16(0), y = r.getUint16(2);
      final rw = r.getUint16(4), rh = r.getUint16(6);
      if (r.getInt32(8) != 0) throw const SocketException('Encoding tidak didukung');
      final pixels = await _read(rw * rh * 4);
      for (var row = 0; row < rh; row++) {
        final start = ((y + row) * _w + x) * 4;
        _fb.setRange(start, start + rw * 4, pixels, row * rw * 4);
        for (var a = start + 3; a < start + rw * 4; a += 4) {
          _fb[a] = 255;
        }
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(_fb, _w, _h, ui.PixelFormat.rgba8888, done.complete);
    final image = await done.future;
    if (!mounted) return image.dispose();
    setState(() {
      _image?.dispose();
      _image = image;
    });
  }

  void _pointer(Offset p, Size box, int mask) {
    if (_image == null) return;
    final scale = math.min(box.width / _w, box.height / _h);
    final x = ((p.dx - (box.width - _w * scale) / 2) / scale).round().clamp(0, _w - 1);
    final y = ((p.dy - (box.height - _h * scale) / 2) / scale).round().clamp(0, _h - 1);
    _send([5, mask, ..._be16(x), ..._be16(y)]);
  }

  void _key(int sym) {
    for (final down in [1, 0]) {
      _send([4, down, 0, 0, ..._be16(sym >> 16), ..._be16(sym)]);
    }
  }

  void _typed(String value) {
    if (value.isEmpty) {
      _key(0xff08); // hapus
    } else {
      for (final r in value.substring(1).runes) {
        _key(r <= 255 ? r : 0x01000000 + r);
      }
    }
    _text.value = const TextEditingValue(text: ' ', selection: TextSelection.collapsed(offset: 1));
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              const Expanded(child: Text('Desktop')),
              TextButton(
                onPressed: () => setState(() => _right = !_right),
                child: Text(_right ? 'Klik kanan' : 'Klik kiri'),
              ),
              IconButton(
                tooltip: 'Papan ketik',
                icon: const Icon(Icons.keyboard),
                onPressed: () {
                  _focus.unfocus();
                  Future.microtask(_focus.requestFocus);
                },
              ),
            ]),
            // Kolom ketik tersembunyi untuk memanggil papan ketik ponsel.
            SizedBox(
              height: 1,
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  onChanged: _typed,
                  onEditingComplete: () => _key(0xff0d),
                ),
              ),
            ),
            Expanded(
              child: _error != null
                  ? Center(child: Text(_error!, textAlign: TextAlign.center))
                  : _image == null
                      ? const Center(child: CircularProgressIndicator())
                      : LayoutBuilder(
                          builder: (_, c) => Listener(
                            onPointerDown: (e) => _pointer(e.localPosition, c.biggest, _right ? 4 : 1),
                            onPointerMove: (e) => _pointer(e.localPosition, c.biggest, _right ? 4 : 1),
                            onPointerUp: (e) => _pointer(e.localPosition, c.biggest, 0),
                            child: SizedBox.expand(child: RawImage(image: _image, fit: BoxFit.contain)),
                          ),
                        ),
            ),
          ]),
        ),
      );
}
